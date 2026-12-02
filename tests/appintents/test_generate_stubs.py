#!/usr/bin/env python3
"""Exercise stub generation failure handling without an SDK or Mach-O tools."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


TOOL = Path(__file__).resolve().parents[2] / "src/frameworks/AppIntents/generate-stubs.py"


class StubGeneration(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.binary = self.root / "Word"
        self.binary.write_bytes(b"\xcf\xfa\xed\xfe")
        self.rules = self.root / "libraries.txt"
        self.rules.write_text("SwiftUI\nOther\n")
        self.output = self.root / "aliases.c"
        self.output.write_text("previous verified output\n")
        self.previous = self.output.read_bytes()
        self.provider = self.root / "provider.dylib"
        self.provider.touch()
        self.bin = self.root / "bin"
        self.bin.mkdir()
        nm = self.bin / "llvm-nm"
        nm.write_text(
            f"#!{sys.executable}\n"
            "import os, pathlib, sys\n"
            "name = pathlib.Path(sys.argv[-1]).name\n"
            "if name == os.environ.get('FAIL_NM'):\n"
            "    print('deliberate inspection failure', file=sys.stderr)\n"
            "    sys.exit(7)\n"
            "if '-u' in sys.argv:\n"
            "    print('(undefined) external _$s7SwiftUI5OwnedVN (from SwiftUI)')\n"
            "    print('(undefined) external _$s7SwiftUI7MissingVN (from SwiftUI)')\n"
            "    print('(undefined) external _$s7SwiftUI7MissingV4moveyyF (from SwiftUI)')\n"
            "    print('(undefined) external _$s7SwiftUI7MissingV5valueSivpMV (from SwiftUI)')\n"
            "    print('(undefined) external _OtherFunction (from Other)')\n"
            "    print('(undefined) external _OBJC_CLASS_$_Ignored (from SwiftUI)')\n"
            "else:\n"
            "    print('0000000000000000 T _$s7SwiftUI5OwnedVN')\n"
        )
        nm.chmod(0o755)

    def run_tool(self, *options, binary=None, fail_nm=None, missing_nm=False):
        env = dict(os.environ)
        env["PATH"] = str(self.root / "missing-bin" if missing_nm else self.bin)
        if fail_nm is not None:
            env["FAIL_NM"] = fail_nm
        return subprocess.run(
            [sys.executable, str(TOOL), str(binary or self.binary), str(self.rules),
             str(self.output), *map(str, options)],
            env=env, capture_output=True, text=True,
        )

    def assert_failure_preserves_output(self, result, path):
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(str(path), result.stderr)
        self.assertEqual(self.output.read_bytes(), self.previous)

    def test_success_excludes_real_provider_and_preserves_filtering(self):
        result = self.run_tool("--provided-by", self.provider)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            self.output.read_text(),
            '#include "CompatibilityStub.h"\n'
            'COMPATIBILITY_FUNCTION("_$s7SwiftUI7MissingV4moveyyF");\n'
            'COMPATIBILITY_PROPERTY_DESCRIPTOR("_$s7SwiftUI7MissingV5valueSivpMV");\n'
            'COMPATIBILITY_ALIAS("_$s7SwiftUI7MissingVN");\n'
            'COMPATIBILITY_ALIAS("_OtherFunction");\n',
        )

    def test_swift_only_filters_c_exports(self):
        result = self.run_tool("--swift-only", "--provided-by", self.provider)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("_OtherFunction", self.output.read_text())
        self.assertIn("_$s7SwiftUI7MissingVN", self.output.read_text())

    def test_provider_inspection_failure_preserves_verified_output(self):
        result = self.run_tool("--provided-by", self.provider, fail_nm=self.provider.name)
        self.assert_failure_preserves_output(result, self.provider)
        self.assertIn("deliberate inspection failure", result.stderr)

    def test_provider_failure_creates_no_output_when_absent(self):
        self.output.unlink()
        result = self.run_tool("--provided-by", self.provider, fail_nm=self.provider.name)
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.output.exists())

    def test_missing_provider_fails_instead_of_becoming_empty_scan(self):
        missing = self.root / "missing-provider.dylib"
        self.assert_failure_preserves_output(self.run_tool("--provided-by", missing), missing)

    def test_input_inspection_failure_preserves_verified_output(self):
        self.assert_failure_preserves_output(
            self.run_tool(fail_nm=self.binary.name), self.binary
        )

    def test_missing_nm_preserves_verified_output(self):
        self.assert_failure_preserves_output(self.run_tool(missing_nm=True), self.binary)

    def test_missing_binary_preserves_verified_output(self):
        missing = self.root / "missing-binary"
        self.assert_failure_preserves_output(self.run_tool(binary=missing), missing)

    def test_directory_inputs_skip_non_macho_and_accept_empty_provider_stage(self):
        inputs = self.root / "bundle"
        inputs.mkdir()
        (inputs / "Contents").mkdir()
        (inputs / "Contents" / "Word").write_bytes(self.binary.read_bytes())
        (inputs / "not-mach-o.txt").write_text("resource")
        providers = self.root / "empty-provider-stage"
        providers.mkdir()
        result = self.run_tool("--provided-by", providers, binary=inputs)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("_$s7SwiftUI5OwnedVN", self.output.read_text())

    def test_failure_inside_provider_directory_does_not_publish_partial_scan(self):
        providers = self.root / "providers"
        providers.mkdir()
        (providers / "good.dylib").touch()
        bad = providers / "bad.dylib"
        bad.touch()
        self.assert_failure_preserves_output(
            self.run_tool("--provided-by", providers, fail_nm=bad.name), bad
        )


if __name__ == "__main__":
    unittest.main()
