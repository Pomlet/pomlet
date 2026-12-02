import argparse
import ctypes as c
import ctypes.util
from pathlib import Path
import time

parser = argparse.ArgumentParser()
parser.add_argument('--display', required=True)
parser.add_argument('--phase-file', required=True, type=Path)
parser.add_argument('--log', required=True, type=Path)
parser.add_argument('--x11-library', default=ctypes.util.find_library('X11') or 'libX11.so.6')
args = parser.parse_args()
x = c.CDLL(args.x11_library)
x.XOpenDisplay.argtypes = [c.c_char_p]
x.XOpenDisplay.restype = c.c_void_p
x.XDefaultRootWindow.argtypes = [c.c_void_p]
x.XDefaultRootWindow.restype = c.c_ulong
x.XQueryTree.argtypes = [c.c_void_p, c.c_ulong, c.POINTER(c.c_ulong), c.POINTER(c.c_ulong), c.POINTER(c.POINTER(c.c_ulong)), c.POINTER(c.c_uint)]
x.XFetchName.argtypes = [c.c_void_p, c.c_ulong, c.POINTER(c.c_char_p)]
x.XGetGeometry.argtypes = [c.c_void_p, c.c_ulong, c.POINTER(c.c_ulong), c.POINTER(c.c_int), c.POINTER(c.c_int), c.POINTER(c.c_uint), c.POINTER(c.c_uint), c.POINTER(c.c_uint), c.POINTER(c.c_uint)]
x.XGetImage.argtypes = [c.c_void_p, c.c_ulong, c.c_int, c.c_int, c.c_uint, c.c_uint, c.c_ulong, c.c_int]
x.XGetImage.restype = c.c_void_p
x.XGetPixel.argtypes = [c.c_void_p, c.c_int, c.c_int]
x.XGetPixel.restype = c.c_ulong
x.XDestroyImage.argtypes = [c.c_void_p]
x.XFree.argtypes = [c.c_void_p]
x.XCloseDisplay.argtypes = [c.c_void_p]
display = x.XOpenDisplay(args.display.encode())
assert display, f"{args.display} is unavailable"
root = x.XDefaultRootWindow(display)
phase_file = args.phase_file
log = args.log

def find_window():
    tree_root, parent, children, count = c.c_ulong(), c.c_ulong(), c.POINTER(c.c_ulong)(), c.c_uint()
    x.XQueryTree(display, root, c.byref(tree_root), c.byref(parent), c.byref(children), c.byref(count))
    result = None
    for index in range(count.value):
        name = c.c_char_p()
        x.XFetchName(display, children[index], c.byref(name))
        if name.value == b'Pomlet Frame Overflow Test':
            result = children[index]
        if name:
            x.XFree(name)
    if children:
        x.XFree(children)
    return result

def capture(window):
    tree_root, posx, posy = c.c_ulong(), c.c_int(), c.c_int()
    width, height, border, depth = c.c_uint(), c.c_uint(), c.c_uint(), c.c_uint()
    assert x.XGetGeometry(display, window, c.byref(tree_root), c.byref(posx), c.byref(posy), c.byref(width), c.byref(height), c.byref(border), c.byref(depth))
    image = x.XGetImage(display, window, 0, 0, width.value, height.value, 0xffffffff, 2)
    assert image, 'XGetImage failed'
    red = []
    for row in range(height.value):
        for column in range(width.value):
            if x.XGetPixel(image, column, row) & 0xffffff == 0xff0000:
                red.append((column, row))
    x.XDestroyImage(image)
    bounds = None if not red else (min(p[0] for p in red), min(p[1] for p in red), max(p[0] for p in red) + 1, max(p[1] for p in red) + 1)
    return len(red), bounds, (width.value, height.value)

try:
    for phase, expected in [('open', (9600, (100, 80, 220, 160), (300, 200))), ('clip', (2400, (100, 80, 160, 120), (300, 200))), ('move', (2400, (110, 70, 170, 110), (300, 200))), ('open-again', (9600, (110, 70, 230, 150), (300, 200))), ('resize', (9600, (110, 120, 230, 200), (400, 250)))]:
        phase_file.write_text(phase)
        deadline = time.monotonic() + 8
        actual = None
        while time.monotonic() < deadline:
            if log.exists() and 'WINDOW_PHASE ' + phase + '\n' in log.read_text():
                window = find_window()
                if window:
                    actual = capture(window)
                    if actual == expected:
                        break
            time.sleep(0.05)
        assert actual == expected, (phase, actual, expected, log.read_text())
        print('WINDOW PIXELS', phase, actual, flush=True)
    print('ACTUAL X11 WINDOW OVERFLOW CLIP TOGGLE MOVE RESIZE PASS', flush=True)
finally:
    phase_file.write_text('done')
    x.XCloseDisplay(display)
