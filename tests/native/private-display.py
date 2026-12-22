#!/usr/bin/env python3
"""Verify that every Xwayland display of one private sway keeps the requested root size.

Usage: private-display.py SWAY. Starts its own sway and three displays, then stops them.
"""

import ctypes
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

repo = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(repo / 'tools'))
import app_x11  # noqa: E402

displays = [f':{n}' for n in range(80, 90) if not Path(f'/tmp/.X11-unix/X{n}').exists()][:3]
x11 = app_x11.library('X11', 'libX11.so.6')
x11.XOpenDisplay.restype = ctypes.c_void_p
x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
x11.XDisplayWidth.argtypes = [ctypes.c_void_p, ctypes.c_int]
x11.XDisplayHeight.argtypes = [ctypes.c_void_p, ctypes.c_int]
x11.XCloseDisplay.argtypes = [ctypes.c_void_p]


def root_size(display):
    handle = x11.XOpenDisplay(display.encode())
    if not handle:
        return None
    try:
        return x11.XDisplayWidth(handle, 0), x11.XDisplayHeight(handle, 0)
    finally:
        x11.XCloseDisplay(handle)


def main():
    if len(sys.argv) != 2 or len(displays) < 3:
        raise SystemExit('Usage: private-display.py SWAY (needs three free displays from :80 to :89)')
    with tempfile.TemporaryDirectory(prefix='pdt-', dir='/tmp') as scratch:
        environment = dict(os.environ, POMLET_DISPLAY_RUNTIME=f'{scratch}/run', XDG_STATE_HOME=f'{scratch}/state')
        try:
            for display in displays:
                subprocess.run([repo / 'tools/private-display', sys.argv[1], display, '1600x1000'],
                               env=environment, check=True, stdout=subprocess.DEVNULL)
            deadline = time.monotonic() + 20
            while time.monotonic() < deadline and None in map(root_size, displays):
                time.sleep(0.5)

            # A tiled root shrinks only after sway configures it.
            time.sleep(3)
            sizes = {display: root_size(display) for display in displays}
            for display, size in sizes.items():
                print(f'{display} root {size}')
            if any(size != (1600, 1000) for size in sizes.values()):
                raise SystemExit('FAIL: a display root does not keep 1600x1000')
            print('PASS')
        finally:
            for display in displays:
                subprocess.run(['pkill', '-f', f'^Xwayland {display} '], check=False)
            pid = Path(f'{scratch}/state/pomlet-dev/private-display/sway.pid')
            if pid.exists():
                os.kill(int(pid.read_text()), signal.SIGTERM)


if __name__ == '__main__':
    main()
