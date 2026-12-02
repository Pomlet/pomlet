import ctypes as c
import collections
import json
import time
import argparse
import os
from ctypes.util import find_library
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('display')
parser.add_argument('output')
parser.add_argument('--expect-colors', action='store_true')
args = parser.parse_args()
x = c.CDLL(os.environ.get('POMLET_X11_LIBRARY') or find_library('X11') or 'libX11.so.6')
x.XOpenDisplay.argtypes = [c.c_char_p]
x.XOpenDisplay.restype = c.c_void_p
x.XDefaultRootWindow.argtypes = [c.c_void_p]
x.XDefaultRootWindow.restype = c.c_ulong
x.XQueryTree.argtypes = [c.c_void_p, c.c_ulong, c.POINTER(c.c_ulong), c.POINTER(c.c_ulong), c.POINTER(c.POINTER(c.c_ulong)), c.POINTER(c.c_uint)]
x.XFetchName.argtypes = [c.c_void_p, c.c_ulong, c.POINTER(c.c_char_p)]
x.XFree.argtypes = [c.c_void_p]
x.XGetGeometry.argtypes = [c.c_void_p, c.c_ulong, c.POINTER(c.c_ulong), c.POINTER(c.c_int), c.POINTER(c.c_int), c.POINTER(c.c_uint), c.POINTER(c.c_uint), c.POINTER(c.c_uint), c.POINTER(c.c_uint)]
x.XGetImage.argtypes = [c.c_void_p, c.c_ulong, c.c_int, c.c_int, c.c_uint, c.c_uint, c.c_ulong, c.c_int]
x.XGetImage.restype = c.c_void_p
x.XGetPixel.argtypes = [c.c_void_p, c.c_int, c.c_int]
x.XGetPixel.restype = c.c_ulong
x.XDestroyImage.argtypes = [c.c_void_p]
x.XCloseDisplay.argtypes = [c.c_void_p]
@c.CFUNCTYPE(c.c_int, c.c_void_p, c.c_void_p)
def on_error(display, event):
    return 0
x.XSetErrorHandler.argtypes = [c.c_void_p]
x.XSetErrorHandler(c.cast(on_error, c.c_void_p))
d = x.XOpenDisplay(args.display.encode())
assert d

def children(wid):
    root = c.c_ulong()
    parent = c.c_ulong()
    items = c.POINTER(c.c_ulong)()
    count = c.c_uint()
    if not x.XQueryTree(d, wid, c.byref(root), c.byref(parent), c.byref(items), c.byref(count)):
        return []
    result = [items[i] for i in range(count.value)]
    if items:
        x.XFree(items)
    return result

def tree(wid):
    result = []
    for child in children(wid):
        result.append(child)
        result.extend(tree(child))
    return result

def title(wid):
    value = c.c_char_p()
    if not x.XFetchName(d, wid, c.byref(value)):
        return ''
    name = value.value.decode() if value.value else ''
    if value:
        x.XFree(value)
    return name

found = None
for attempt in range(50):
    found = next((wid for wid in tree(x.XDefaultRootWindow(d)) if title(wid) == 'pomlet-presentation-fixture'), None)
    if found:
        break
    time.sleep(0.05)
assert found, 'owned fixture window not found'
time.sleep(0.05)
report = []
for wid in [found] + tree(found):
    root = c.c_ulong()
    xx, yy = c.c_int(), c.c_int()
    width, height, border, depth = c.c_uint(), c.c_uint(), c.c_uint(), c.c_uint()
    assert x.XGetGeometry(d, wid, c.byref(root), c.byref(xx), c.byref(yy), c.byref(width), c.byref(height), c.byref(border), c.byref(depth))
    print('GEOMETRY', hex(wid), xx.value, yy.value, width.value, height.value, depth.value, flush=True)
    if depth.value == 0:
        continue
    image = x.XGetImage(d, wid, 0, 0, width.value, height.value, c.c_ulong(-1).value, 2)
    if not image:
        print('NONVIEWABLE', hex(wid), flush=True)
        continue
    print('CAPTURE', hex(wid), xx.value, yy.value, width.value, height.value, hex(image), flush=True)
    counts = collections.Counter(x.XGetPixel(image, px, py) & 0xffffff for py in range(height.value) for px in range(width.value))
    x.XDestroyImage(image)
    report.append({'window':hex(wid), 'frame':[xx.value, yy.value, width.value, height.value], 'colors':{hex(k):v for k,v in counts.items()}})
x.XCloseDisplay(d)
Path(args.output).write_text(json.dumps(report, indent=2)+'\n')
print(json.dumps(report))

if args.expect_colors:
    assert len(report) == 2, f'expected one GL child, found {len(report) - 1}'
    assert report[1]['colors'].get('0xff0000') == 256
    assert report[1]['colors'].get('0xff00') == 256
    print('ACTUAL X11 RED/GREEN PRESENTATION PASS')
