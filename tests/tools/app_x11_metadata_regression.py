#!/usr/bin/env python3
"""Exercise application-window observation/capture on an owned, uncomposited X server."""
import argparse
import ctypes as c
import importlib.util
from pathlib import Path
import socket
import subprocess
import tempfile
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--xvfb', required=True, type=Path)
parser.add_argument('--pixel-checker', required=True, type=Path)
parser.add_argument('--module', type=Path,
    default=Path(__file__).resolve().parents[2] / 'tools/app_x11.py')
args = parser.parse_args()
spec = importlib.util.spec_from_file_location('app_x11', args.module)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

with tempfile.TemporaryDirectory(prefix='pomlet-x11-metadata-') as temporary:
    output = Path(temporary)
    number = next(n for n in range(100, 200)
        if not Path(f'/tmp/.X11-unix/X{n}').exists() and not Path(f'/tmp/.X{n}-lock').exists())
    name = f':{number}'
    with (output / 'server.log').open('w') as log:
        server = subprocess.Popen([str(args.xvfb), name, '-screen', '0',
            '800x600x24', '-nolisten', 'tcp'], stdout=log, stderr=log)
    display = None
    try:
        deadline = time.monotonic() + 10
        while True:
            assert server.poll() is None, 'Owned X server exited'
            try:
                with socket.socket(socket.AF_UNIX) as connection:
                    connection.connect(f'/tmp/.X11-unix/X{number}')
                break
            except OSError:
                assert time.monotonic() < deadline, 'Owned X server readiness expired'
                time.sleep(.05)

        x = module.library('X11', 'libX11.so.6')
        def bind(symbol, result, *arguments):
            function = getattr(x, symbol)
            function.restype, function.argtypes = result, arguments
            return function

        pointer, ulong = c.c_void_p, c.c_ulong
        open_display = bind('XOpenDisplay', pointer, c.c_char_p)
        close_display = bind('XCloseDisplay', c.c_int, pointer)
        root = bind('XDefaultRootWindow', ulong, pointer)
        create = bind('XCreateSimpleWindow', ulong, pointer, ulong,
            c.c_int, c.c_int, c.c_uint, c.c_uint, c.c_uint, ulong, ulong)
        intern = bind('XInternAtom', ulong, pointer, c.c_char_p, c.c_int)
        change = bind('XChangeProperty', c.c_int, pointer, ulong, ulong, ulong,
            c.c_int, c.c_int, c.c_char_p, c.c_int)
        map_window = bind('XMapWindow', c.c_int, pointer, ulong)
        unmap_window = bind('XUnmapWindow', c.c_int, pointer, ulong)
        destroy = bind('XDestroyWindow', c.c_int, pointer, ulong)
        sync = bind('XSync', c.c_int, pointer, c.c_int)
        grab_server = bind('XGrabServer', c.c_int, pointer)
        ungrab_server = bind('XUngrabServer', c.c_int, pointer)
        display = open_display(name.encode())
        assert display

        def window(label, width, height, visible):
            value = create(display, root(display), 0, 0, width, height, 0, 0, 0x13579b)
            kind = label + b'\0' + label + b'\0'
            change(display, value, intern(display, b'WM_CLASS', 0),
                intern(display, b'STRING', 0), 8, 0, kind, len(kind))
            if visible:
                map_window(display, value)
            return value

        foreign = window(b'Other application', 50, 50, True)
        hidden = window(b'Demo', 64, 32, False)
        visible = window(b'Demo', 120, 80, True)
        sync(display, False)
        expected = [{'window': hex(visible), 'size': [120, 80]}]
        assert module.list_windows('Demo', name) == expected, 'Mapped application window was not observed'

        grab_server(display)
        sync(display, False)
        started = time.monotonic()
        try:
            try:
                module.list_windows('Demo', name, timeout=0.5)
            except RuntimeError as error:
                assert 'timed out' in str(error), str(error)
            else:
                raise AssertionError('An unresponsive X server did not time out')
            assert time.monotonic() - started < 3, 'Window observation exceeded its deadline'
        finally:
            ungrab_server(display)
            sync(display, False)
        assert module.list_windows('Demo', name) == expected, 'Observation did not recover after the server resumed'

        captures = module.capture_windows('Demo', output / 'captures', name)
        assert [{k: row[k] for k in ('window', 'size')} for row in captures] == expected
        pixels = int(subprocess.check_output([str(args.pixel_checker),
            captures[0]['capture'], '0x13579b'], text=True))
        assert pixels == 120 * 80, 'Capture did not preserve the owned window pixels'
        assert module.list_windows('Demo', name) == expected, 'Capture changed window visibility'
        unmap_window(display, visible)
        sync(display, False)
        assert module.list_windows('Demo', name) == [], 'Unmapped application window was reported'
        for value in (visible, hidden, foreign):
            destroy(display, value)
        sync(display, False)
        assert module.list_windows('Demo', name) == [], 'Destroyed windows were reported'
        print('APP X11 PASS timeout/recovery, mapped/unmapped/foreign/destroyed windows and uncomposited capture')
    finally:
        if display:
            close_display(display)
        server.terminate()
        server.wait(timeout=5)
