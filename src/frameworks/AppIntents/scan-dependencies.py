#!/usr/bin/env python3

import os
import subprocess
import sys
from pathlib import Path

application = Path(sys.argv[1])
prefix = Path(sys.argv[2])
magics = {b"\xca\xfe\xba\xbe", b"\xcf\xfa\xed\xfe", b"\xfe\xed\xfa\xcf"}
missing = set()

for binary in application.rglob("*"):
    if not binary.is_file():
        continue
    try:
        with binary.open("rb") as stream:
            if stream.read(4) not in magics:
                continue
        output = subprocess.check_output(
            ["llvm-objdump", "--macho", "--dylibs-used", binary],
            stderr=subprocess.DEVNULL,
            text=True,
        )
    except (OSError, subprocess.CalledProcessError):
        continue
    for line in output.splitlines():
        dependency = line.strip().split(" (compatibility", 1)[0]
        if not dependency.startswith(("/System/", "/usr/")):
            continue
        installed = prefix / dependency.lstrip("/")
        if not installed.exists() or installed.stat().st_size < 1024:
            missing.add(dependency)

print("\n".join(sorted(missing)))
