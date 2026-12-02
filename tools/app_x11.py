"""List or capture an application's X11 windows, by WM_CLASS, on the selected display."""

import ctypes as c
import ctypes.util
import json
import os
from pathlib import Path
import struct
import subprocess
import sys
import zlib


class _WindowAttributes(c.Structure):
    _fields_ = [
        ('x', c.c_int), ('y', c.c_int), ('width', c.c_int), ('height', c.c_int),
        ('border_width', c.c_int), ('depth', c.c_int), ('visual', c.c_void_p),
        ('root', c.c_ulong), ('class_', c.c_int), ('bit_gravity', c.c_int),
        ('win_gravity', c.c_int), ('backing_store', c.c_int),
        ('backing_planes', c.c_ulong), ('backing_pixel', c.c_ulong),
        ('save_under', c.c_int), ('colormap', c.c_ulong),
        ('map_installed', c.c_int), ('map_state', c.c_int),
        ('all_event_masks', c.c_long), ('your_event_mask', c.c_long),
        ('do_not_propagate_mask', c.c_long), ('override_redirect', c.c_int),
        ('screen', c.c_void_p),
    ]


def library(name, soname):
    override = os.environ.get('POMLET_' + name.upper() + '_LIBRARY')
    candidates = [override] if override else [ctypes.util.find_library(name), soname]
    if not override:
        # Nixpkgs names the X libraries in lower case now (libx11, libxcomposite).
        candidates += [str(p) for package in (name, name.lower())
                       for p in sorted(Path('/nix/store').glob(f'*-lib{package}-*/lib/{soname}'))]
    for candidate in filter(None, candidates):
        try:
            return c.CDLL(candidate)
        except OSError:
            continue
    raise RuntimeError(f'Cannot load {name}; set POMLET_{name.upper()}_LIBRARY to its library path')


def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)


def list_windows(wm_class, display_name=None, timeout=3):
    # Xlib can wait indefinitely on a live but unresponsive display server.
    # A worker bounds observation without interrupting the application or its desktop.
    try:
        result = subprocess.run([sys.executable, str(Path(__file__).resolve()),
            '--list', wm_class, display_name or ''], capture_output=True, text=True,
            timeout=timeout)
    except subprocess.TimeoutExpired as error:
        raise RuntimeError('X11 window observation timed out') from error
    if result.returncode:
        raise RuntimeError('X11 window observation failed')
    return json.loads(result.stdout)


def capture_windows(wm_class, destination, display_name=None):
    return _app_windows(wm_class, destination, display_name)


def _app_windows(wm_class, destination, display_name):
    x = library('X11', 'libX11.so.6')
    composite = library('Xcomposite', 'libXcomposite.so.1')

    def bind(lib, name, result, *arguments):
        function = getattr(lib, name)
        function.restype, function.argtypes = result, arguments
        return function

    pointer = c.c_void_p
    ulong = c.c_ulong
    open_display = bind(x, 'XOpenDisplay', pointer, c.c_char_p)
    close_display = bind(x, 'XCloseDisplay', c.c_int, pointer)
    root_window = bind(x, 'XDefaultRootWindow', ulong, pointer)
    free = bind(x, 'XFree', c.c_int, pointer)
    sync = bind(x, 'XSync', c.c_int, pointer, c.c_int)
    intern = bind(x, 'XInternAtom', ulong, pointer, c.c_char_p, c.c_int)
    query = bind(x, 'XQueryTree', c.c_int, pointer, ulong, c.POINTER(ulong), c.POINTER(ulong), c.POINTER(c.POINTER(ulong)), c.POINTER(c.c_uint))
    get_property = bind(x, 'XGetWindowProperty', c.c_int, pointer, ulong, ulong, c.c_long, c.c_long, c.c_int, ulong,
                        c.POINTER(ulong), c.POINTER(c.c_int), c.POINTER(ulong), c.POINTER(ulong), c.POINTER(pointer))
    get_geometry = bind(x, 'XGetGeometry', c.c_int, pointer, ulong, c.POINTER(ulong), c.POINTER(c.c_int), c.POINTER(c.c_int),
                        c.POINTER(c.c_uint), c.POINTER(c.c_uint), c.POINTER(c.c_uint), c.POINTER(c.c_uint))
    get_attributes = bind(x, 'XGetWindowAttributes', c.c_int, pointer, ulong, c.POINTER(_WindowAttributes))
    get_image = bind(x, 'XGetImage', pointer, pointer, ulong, c.c_int, c.c_int, c.c_uint, c.c_uint, ulong, c.c_int)
    get_pixel = bind(x, 'XGetPixel', ulong, pointer, c.c_int, c.c_int)
    destroy_image = bind(x, 'XDestroyImage', c.c_int, pointer)
    free_pixmap = bind(x, 'XFreePixmap', c.c_int, pointer, ulong)
    name_pixmap = bind(composite, 'XCompositeNameWindowPixmap', ulong, pointer, ulong)
    redirect = bind(composite, 'XCompositeRedirectWindow', None, pointer, ulong, c.c_int)
    unredirect = bind(composite, 'XCompositeUnredirectWindow', None, pointer, ulong, c.c_int)
    errors = []

    @c.CFUNCTYPE(c.c_int, pointer, pointer)
    def on_error(display, event):
        errors.append(True)
        return 0

    set_handler = bind(x, 'XSetErrorHandler', pointer, pointer)
    display = open_display(display_name.encode() if display_name else None)
    if not display:
        raise RuntimeError('Cannot open DISPLAY')
    previous_handler = set_handler(c.cast(on_error, pointer))

    expected = wm_class.encode() + b'\0' + wm_class.encode() + b'\0'

    def app_class(window):
        kind, count, remaining = ulong(), ulong(), ulong()
        format_, data = c.c_int(), pointer()
        try:
            result = get_property(display, window, intern(display, b'WM_CLASS', 0), 0, 256, 0, 0,
                                  c.byref(kind), c.byref(format_), c.byref(count), c.byref(remaining), c.byref(data))
            return result == 0 and format_.value == 8 and data.value and c.string_at(data, count.value) == expected
        finally:
            if data.value:
                free(data)

    def children(window, depth=0):
        if depth > 4:
            return
        root, parent, count = ulong(), ulong(), c.c_uint()
        items = c.POINTER(ulong)()
        if not query(display, window, c.byref(root), c.byref(parent), c.byref(items), c.byref(count)):
            return
        try:
            found = [items[i] for i in range(count.value)]
        finally:
            if items:
                free(items)
        for child in found:
            yield child
            yield from children(child, depth + 1)

    captures = []
    if destination is not None:
        destination.mkdir(parents=True, exist_ok=True)
    try:
        for window in children(root_window(display)):
            if not app_class(window):
                continue
            if destination is None:
                # A normal X11 desktop can have visible windows without a
                # compositor redirecting them into named backing pixmaps.
                attributes = _WindowAttributes()
                if get_attributes(display, window, c.byref(attributes)) and attributes.map_state == 2:
                    captures.append({'window': hex(window), 'size': [attributes.width, attributes.height]})
                continue
            errors.clear()
            pixmap = name_pixmap(display, window)
            sync(display, 0)
            redirected = False
            if errors or not pixmap:
                # Acquire backing for this window when the desktop has
                # no compositor. Automatic mode preserves normal presentation.
                errors.clear()
                redirect(display, window, 0)
                sync(display, 0)
                if not errors:
                    redirected = True
                    pixmap = name_pixmap(display, window)
                    sync(display, 0)
            if errors or not pixmap:
                if redirected:
                    unredirect(display, window, 0)
                continue
            image = None
            try:
                root, xx, yy = ulong(), c.c_int(), c.c_int()
                width, height, border, depth = (c.c_uint() for _ in range(4))
                if not get_geometry(display, pixmap, c.byref(root), c.byref(xx), c.byref(yy), c.byref(width), c.byref(height), c.byref(border), c.byref(depth)):
                    continue
                if not 0 < width.value * height.value <= 32_000_000:
                    raise RuntimeError('Unexpected screenshot dimensions')
                image = get_image(display, pixmap, 0, 0, width.value, height.value, 0xffffffff, 2)
                sync(display, 0)
                if errors or not image:
                    continue
                pixels = bytearray()
                for row in range(height.value):
                    pixels.append(0)  # PNG filter: none.
                    for column in range(width.value):
                        value = get_pixel(image, column, row)
                        pixels.extend(((value >> 16) & 255, (value >> 8) & 255, value & 255))
                path = destination / f'window-{window:#x}.png'
                path.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width.value, height.value, 8, 2, 0, 0, 0))
                                 + chunk(b'IDAT', zlib.compress(pixels)) + chunk(b'IEND', b''))
                captures.append({'window': hex(window), 'size': [width.value, height.value], 'capture': str(path)})
            finally:
                if image:
                    destroy_image(image)
                free_pixmap(display, pixmap)
                if redirected:
                    unredirect(display, window, 0)
        sync(display, 0)
    finally:
        close_display(display)
        set_handler(previous_handler)
    if destination is not None and not captures:
        raise RuntimeError('No composited window of the application available; no other application was captured')
    return captures


if __name__ == '__main__':
    if len(sys.argv) != 4 or sys.argv[1] != '--list':
        raise SystemExit('Usage: app_x11.py --list WM_CLASS DISPLAY')
    print(json.dumps(_app_windows(sys.argv[2], None, sys.argv[3] or None)))
