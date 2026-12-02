#!/usr/bin/env python3

import argparse
import os
from pathlib import Path
import stat
import subprocess
import tempfile


def inspect_symbols(path, *flags):
    try:
        return subprocess.check_output(
            ["llvm-nm", *flags, path], stderr=subprocess.PIPE, text=True
        ).splitlines()
    except subprocess.CalledProcessError as error:
        raise RuntimeError(f"llvm-nm failed for {path}: {error.stderr.strip()}") from error
    except OSError as error:
        raise RuntimeError(f"Cannot inspect {path} with llvm-nm: {error}") from error


def require_input(path):
    if not path.is_file() and not path.is_dir():
        raise RuntimeError(f"Input is not a file or directory: {path}")


# Swift entities that are read as data rather than called keep the shared alias.
SWIFT_DATA_SUFFIXES = (
    "Mn", "Mp", "Mc", "MV", "N", "Mf", "Mm", "Mo", "ML", "Ml", "MXE", "MXM", "MXX", "MXC",
    "Tq", "Tl", "Tb", "Tn", "Wp", "WP", "WG", "WV", "WL", "Wvd", "Wvi", "vp",
)


def is_swift_function(symbol):
    return symbol.startswith(("_$s", "_$e")) and not symbol.endswith(SWIFT_DATA_SUFFIXES)


def stub_kind(symbol):
    if symbol.startswith(("_$s", "_$e")) and symbol.endswith("MV"):
        return "PROPERTY_DESCRIPTOR"
    return "FUNCTION" if is_swift_function(symbol) else "ALIAS"


def write_source(output, symbols):
    source = ['#include "CompatibilityStub.h"\n']
    source.extend(
        f'COMPATIBILITY_{stub_kind(symbol)}("{symbol}");\n'
        for symbol in sorted(symbols)
    )
    mode = stat.S_IMODE(output.stat().st_mode) if output.exists() else 0o644
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=output.parent, delete=False) as stream:
            temporary = Path(stream.name)
            stream.write("".join(source))
        temporary.chmod(mode)
        os.replace(temporary, output)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description="Generate aliases for unsupported imports.")
    parser.add_argument("binary", type=Path)
    parser.add_argument("library_list", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--swift-only", action="store_true")
    parser.add_argument("--provided-by", type=Path, action="append", default=[])
    args = parser.parse_args()

    require_input(args.binary)
    for provider in args.provided_by:
        require_input(provider)

    rules = [
        (line.removeprefix("swift:"), line.startswith("swift:"))
        for line in args.library_list.read_text().splitlines()
    ]
    symbols = set()
    inputs = [args.binary] if args.binary.is_file() else args.binary.rglob("*")
    magics = {b"\xca\xfe\xba\xbe", b"\xcf\xfa\xed\xfe", b"\xfe\xed\xfa\xcf"}
    for candidate in inputs:
        if not candidate.is_file():
            continue
        with candidate.open("rb") as stream:
            if stream.read(4) not in magics:
                continue
        for line in inspect_symbols(candidate, "-u", "-m"):
            matches = [swift for library, swift in rules if f"(from {library})" in line]
            if not matches:
                continue
            symbol = line.split("external ", 1)[1].split(" ", 1)[0]
            if symbol.startswith(("_OBJC_CLASS_$_", "_OBJC_METACLASS_$_")):
                continue
            if (args.swift_only or all(matches)) and not symbol.startswith(("_$s", "_$e")):
                continue
            symbols.add(symbol)

    provided_symbols = set()
    for provided_path in args.provided_by:
        # An existing empty directory can be a legitimate build-stage input.
        providers = [provided_path] if provided_path.is_file() else provided_path.rglob("*.dylib")
        for provider in providers:
            lines = inspect_symbols(provider, "-g", "--defined-only")
            provided_symbols.update(line.rsplit(None, 1)[-1] for line in lines if line.strip())

    write_source(args.output, symbols - provided_symbols)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError) as error:
        raise SystemExit(f"generate-stubs: {error}") from error
