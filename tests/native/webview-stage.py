#!/usr/bin/env python3
"""Check the background of views the helper renders offscreen on Wayland.

Usage: webview-stage.py HELPER X11_LIBRARY OUTPUT_DIRECTORY CERTIFICATE KEY
Run through run-webview.py --weston, which owns the private compositor.
A view without a drawn background must send transparent pixels where its page
paints nothing, whatever the GTK theme's window colour is.
"""
import os
from pathlib import Path
import socket
import struct
import subprocess
import sys
import time

helper, output_directory = sys.argv[1], Path(sys.argv[3])
assert os.environ.get('WAYLAND_DISPLAY') and os.environ.get('POMLET_WESTON_SCREENSHOOTER'), \
    'Use the runner-owned private compositor'

WIDTH, HEIGHT = 200, 100
MARKER = (40, 40)
PAGE = (b'<!doctype html><body style="margin:0">'
    b'<div style="width:%dpx;height:%dpx;background:rgb(17,131,221)"></div>' % MARKER)
# Frames carry premultiplied BGRA.
BLUE = bytes((221, 131, 17, 255))


def view_pixels(draws_background):
    ours, peer = socket.socketpair()
    ours.settimeout(15)

    def prepare():
        os.dup2(peer.fileno(), 3)
        os.set_inheritable(3, True)

    # An opaque light theme makes a leaked window colour visible.
    environment = dict(os.environ, GDK_BACKEND='wayland', GTK_THEME='Default:light')
    environment.pop('DISPLAY', None)
    with (output_directory / 'stage-helper.log').open('ab') as log:
        process = subprocess.Popen([helper], preexec_fn=prepare, close_fds=False, env=environment,
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=log)
    peer.close()

    def send(opcode, data=b'', identifier=0):
        ours.sendall(struct.pack('!III', len(data), opcode, identifier) + data)

    def exact(count):
        result = b''
        while len(result) < count:
            part = ours.recv(count - len(result))
            assert part, 'Engine disconnected before its reply'
            result += part
        return result

    canvas = {}
    try:
        send(1, struct.pack('!IIIIIQ', 12, 0, WIDTH, HEIGHT, 0, 1))
        send(21, struct.pack('!I', int(draws_background)))
        base = b'http://127.0.0.1/'
        send(3, struct.pack('!I', len(base)) + base + PAGE)
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline:
            size, opcode, identifier = struct.unpack('!III', exact(12))
            payload = exact(size)
            if opcode in (102, 106):
                send(4, struct.pack('!I', 1), identifier)
            assert opcode != 104, 'Local page failed to load'
            if opcode != 109:
                continue
            width, height, x, y, w, h = struct.unpack('!6I', payload[:24])
            assert (width, height) == (WIDTH, HEIGHT), 'Frame has the wrong canvas size'
            for row in range(h):
                for column in range(w):
                    start = 24 + (row * w + column) * 4
                    canvas[(x + column, y + row)] = payload[start:start + 4]
            if canvas.get((10, 10)) == BLUE and (150, 70) in canvas:
                return canvas
        raise AssertionError('The page marker never reached a frame')
    finally:
        ours.close()
        process.terminate()
        process.wait(timeout=10)


drawn = view_pixels(True)
assert drawn[(150, 70)] == bytes((255, 255, 255, 255)), 'A drawn background is not opaque white'
bare = view_pixels(False)
assert bare[(150, 70)] == bytes(4), 'A view without a background leaks %r' % (tuple(bare[(150, 70)]),)
print('webview stage background: PASS')
