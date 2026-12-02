"""Replace only an owned copied executable while its signing object is open."""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prefix", required=True)
    parser.add_argument("--runner", required=True)
    parser.add_argument("--config", required=True)
    parser.add_argument("--log", required=True)
    args = parser.parse_args()
    if not re.fullmatch(r"/tmp/pomlet-owned-cache-[0-9a-f]{12}", args.prefix):
        parser.error("requires an owned disposable prefix")

    pid = subprocess.check_output(["podman", "inspect", "--format", "{{.State.Pid}}",
                                   "pomlet-darling-baseline"], text=True).strip()
    if not pid.isdecimal() or int(pid) <= 0:
        raise RuntimeError("test runtime is not running")
    root = Path("/proc") / pid / "root" / args.prefix.lstrip("/")
    marker = root / "private/var/db/pomlet-owned-cache-marker"
    if root.is_symlink() or marker.is_symlink() or not marker.is_file():
        raise RuntimeError("owned prefix marker missing")
    directory = root / "private/var/db"
    ready = directory / "pomlet-pinned-signing-ready"
    go = directory / "pomlet-pinned-signing-go"
    validated = directory / "pomlet-pinned-signing-validated"
    tampered = directory / "pomlet-pinned-signing-tampered"
    if any(path.exists() for path in (ready, go, validated, tampered)):
        raise RuntimeError("test gates already exist; use a fresh owned fixture")

    with Path(args.log).open("w") as log:
        process = subprocess.Popen([sys.executable, args.runner, "--config", args.config,
                                    "--clang-flag=-framework", "--clang-flag=Security",
                                    "WordPinnedSignature"], stdout=log, stderr=subprocess.STDOUT)
        try:
            deadline = time.monotonic() + 45
            while not ready.exists():
                if process.poll() is not None or time.monotonic() > deadline:
                    raise RuntimeError("pinned fixture did not become ready; see " + args.log)
                time.sleep(0.05)

            executable = directory / "pomlet-owned-word.app/Contents/MacOS/Microsoft Word"
            replacement = executable.with_name("pomlet-owned-replacement")
            backup = executable.with_name("pomlet-owned-pinned-original")
            if executable.is_symlink() or replacement.exists() or backup.exists():
                raise RuntimeError("unexpected owned executable state")
            shutil.copyfile(executable, replacement)
            shutil.copymode(executable, replacement)

            # Existing bounded Mach-O parser; public executable code only.
            sys.path.insert(0, "/tmp/pomlet-callback1103")
            from static_office import Image

            def alter_code(path):
                image = Image(path)
                address, size = image.sections["__text"]
                assert size > 128
                offset = image.offset(address + 128)
                image.data.close()
                image.file.close()
                with path.open("r+b") as output:
                    output.seek(offset)
                    value = output.read(1)
                    assert len(value) == 1
                    output.seek(offset)
                    output.write(bytes([value[0] ^ 1]))

            alter_code(replacement)

            old = executable.stat()
            new = replacement.stat()
            assert (old.st_dev, old.st_ino) != (new.st_dev, new.st_ino)
            os.replace(executable, backup)
            os.replace(replacement, executable)
            go.touch(exist_ok=False)
            print("PINNED SIGNATURE replacedOwnedPath=1 changedCodeBytes=1", flush=True)
            deadline = time.monotonic() + 100
            while not validated.exists() and process.poll() is None:
                if time.monotonic() > deadline:
                    raise RuntimeError("pinned verification did not finish")
                time.sleep(0.05)
            if validated.exists():
                alter_code(backup)
                tampered.touch(exist_ok=False)
                print("PINNED SIGNATURE mutatedOwnedPinnedObject=1 changedCodeBytes=1", flush=True)
            status = process.wait(timeout=100)
            if status:
                raise RuntimeError(f"pinned signature regression status={status}; see " + args.log)
        finally:
            go.touch(exist_ok=True)
            tampered.touch(exist_ok=True)
            try:
                process.wait(timeout=15)
            except subprocess.TimeoutExpired:
                process.terminate()
                process.wait(timeout=5)


if __name__ == "__main__":
    main()
