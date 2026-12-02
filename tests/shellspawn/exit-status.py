#!/usr/bin/env python3
"""Run real child-process status tests using the helper from a candidate source."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

source = Path(sys.argv[1]).read_text()
start = source.index("static int shellExitStatus(")
end = source.index("\nint main(", start)
helper = source[start:end]
harness = Path(__file__).with_name("exit-status-test.c.in").read_text()
test = harness.replace("/* SHELL_EXIT_STATUS_HELPER */", helper)

with tempfile.TemporaryDirectory(prefix="pomlet-shellspawn-status-") as directory:
    path = Path(directory)
    (path / "test.c").write_text(test)
    subprocess.run([os.environ.get("CC", "cc"), "-Wall", "-Wextra", "-Werror", str(path / "test.c"), "-o", str(path / "test")], check=True)
    subprocess.run([str(path / "test")], check=True)
