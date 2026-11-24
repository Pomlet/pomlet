#!/usr/bin/env python3
"""Run the browser/portal fixture on run-webview's private display and bus."""
from pathlib import Path
import subprocess
import sys

build = Path(sys.argv[1]).resolve().parent
subprocess.run([str(build / 'native-passkey-bridge'), str(build / 'web-process-extensions')],
               check=True, timeout=85)
