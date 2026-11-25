#!/usr/bin/env python3
"""Exercise the real native helper on a caller-supplied private X11 display.

Usage: webview.py HELPER X11_LIBRARY OUTPUT_DIRECTORY CERTIFICATE KEY [XTST_LIBRARY]
Run through run-webview.py, which owns and marks the private display.
The fixture creates only local pages and prints no transport contents. An
optional XTest library enables pointer/keyboard verification under Xvfb.
"""
import ctypes as C
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import threading
import os
from pathlib import Path
import socket
import signal
import ssl
import struct
import subprocess
import sys
import tempfile
import shutil
import time
import zlib

helper, library, output_directory, certificate, key = sys.argv[1:6]
xtst_library = sys.argv[6] if len(sys.argv) == 7 else None
private_display = os.environ.get("ORIEL_NATIVE_TEST_DISPLAY")
assert private_display and os.environ.get("DISPLAY") == private_display != ":0", \
    "Use the runner-owned private display"
directory = Path(output_directory)
directory.mkdir(parents=True, exist_ok=True)
(directory / 'engine-status.jsonl').unlink(missing_ok=True)
(directory / 'input-result.json').unlink(missing_ok=True)
x = C.CDLL(library)
xtst = C.CDLL(xtst_library) if xtst_library else None

def bind(name, restype, *argtypes, source=x):
    function = getattr(source, name)
    function.restype, function.argtypes = restype, argtypes
    return function

if xtst:
    fake_motion = bind('XTestFakeMotionEvent', C.c_int, C.c_void_p, C.c_int, C.c_int, C.c_int, C.c_ulong, source=xtst)
    fake_button = bind('XTestFakeButtonEvent', C.c_int, C.c_void_p, C.c_uint, C.c_int, C.c_ulong, source=xtst)
    fake_key = bind('XTestFakeKeyEvent', C.c_int, C.c_void_p, C.c_uint, C.c_int, C.c_ulong, source=xtst)
    get_focus = bind('XGetInputFocus', C.c_int, C.c_void_p, C.POINTER(C.c_ulong), C.POINTER(C.c_int))
    focus_window = bind('XSetInputFocus', C.c_int, C.c_void_p, C.c_ulong, C.c_int, C.c_ulong)
    keycode = bind('XKeysymToKeycode', C.c_ubyte, C.c_void_p, C.c_ulong)
    query_pointer = bind('XQueryPointer', C.c_int, C.c_void_p, C.c_ulong, C.POINTER(C.c_ulong), C.POINTER(C.c_ulong),
        C.POINTER(C.c_int), C.POINTER(C.c_int), C.POINTER(C.c_int), C.POINTER(C.c_int), C.POINTER(C.c_uint))
    translate = bind('XTranslateCoordinates', C.c_int, C.c_void_p, C.c_ulong, C.c_ulong,
        C.c_int, C.c_int, C.POINTER(C.c_int), C.POINTER(C.c_int), C.POINTER(C.c_ulong))

open_display = bind('XOpenDisplay', C.c_void_p, C.c_char_p)
root_window = bind('XDefaultRootWindow', C.c_ulong, C.c_void_p)
create_window = bind('XCreateSimpleWindow', C.c_ulong, C.c_void_p, C.c_ulong,
                     C.c_int, C.c_int, C.c_uint, C.c_uint, C.c_uint, C.c_ulong, C.c_ulong)
map_window = bind('XMapWindow', C.c_int, C.c_void_p, C.c_ulong)
sync = bind('XSync', C.c_int, C.c_void_p, C.c_int)
get_image = bind('XGetImage', C.c_void_p, C.c_void_p, C.c_ulong, C.c_int, C.c_int,
                 C.c_uint, C.c_uint, C.c_ulong, C.c_int)
get_pixel = bind('XGetPixel', C.c_ulong, C.c_void_p, C.c_int, C.c_int)
destroy_image = bind('XDestroyImage', C.c_int, C.c_void_p)
query_tree = bind('XQueryTree', C.c_int, C.c_void_p, C.c_ulong, C.POINTER(C.c_ulong),
                 C.POINTER(C.c_ulong), C.POINTER(C.POINTER(C.c_ulong)), C.POINTER(C.c_uint))
free = bind('XFree', C.c_int, C.c_void_p)
get_attributes = bind('XGetWindowAttributes', C.c_int, C.c_void_p, C.c_ulong, C.c_void_p)
destroy_window = bind('XDestroyWindow', C.c_int, C.c_void_p, C.c_ulong)
close_display = bind('XCloseDisplay', C.c_int, C.c_void_p)
geometry = bind('XGetGeometry', C.c_int, C.c_void_p, C.c_ulong, C.POINTER(C.c_ulong),
    C.POINTER(C.c_int), C.POINTER(C.c_int), C.POINTER(C.c_uint), C.POINTER(C.c_uint),
    C.POINTER(C.c_uint), C.POINTER(C.c_uint))
@C.CFUNCTYPE(C.c_int, C.c_void_p, C.c_void_p)
def x_error(display_pointer, event):
    return 0
set_error_handler = bind('XSetErrorHandler', C.c_void_p, C.c_void_p)
previous_error_handler = set_error_handler(C.cast(x_error, C.c_void_p))
display = open_display(None)
assert display, 'Private display unavailable'
parent = create_window(display, root_window(display), 0, 0, 640, 480, 0, 0, 0)
map_window(display, parent)
sync(display, False)

refused_socket = socket.socket()
refused_socket.bind(('127.0.0.1', 0))
refused_port = refused_socket.getsockname()[1]

requests = []
header_seen = []
application_agent_seen = []
class FixtureHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        requests.append(self.path)
        header_seen.append(self.headers.get("X-Fixture", ""))
        application_agent_seen.append((self.path,
            self.headers.get('User-Agent', '').endswith(' OrielNativeFixture/1.0')))
        if self.path == '/redirect-callback':
            self.send_response(302)
            self.send_header('Location', '/callback?code=owned-fixture-only')
            self.send_header('Content-Length', '0')
            self.end_headers()
            return
        body = ('<!doctype html><h1>HTTP fixture</h1><img src="http://127.0.0.1:%d/refused">' % refused_port).encode()
        if self.path in ('/paint-one', '/paint-two'):
            color = '#1183dd' if self.path == '/paint-one' else '#dd9b11'
            body = ('<!doctype html><style>body{margin:0;background:white}'
                '@keyframes reveal{from{opacity:0}to{opacity:1}}'
                '#card{position:fixed;inset:0;background:%s;transform:translate3d(0,0,0);'
                'opacity:0;animation:reveal .2s forwards}</style><div id="card"></div>' % color).encode()
            if self.path == '/paint-two':
                body = body.replace(b'animation:reveal .2s forwards', b'transition:opacity .2s')
                body += b'<script>requestAnimationFrame(()=>requestAnimationFrame(()=>document.querySelector("#card").style.opacity=1))</script>'
        self.send_response(200)
        self.send_header('Content-Type', 'text/html')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass

server = ThreadingHTTPServer(('127.0.0.1', 0), FixtureHandler)
thread = threading.Thread(target=server.serve_forever, daemon=True)
thread.start()
base_uri = ('http://127.0.0.1:%d' % server.server_port).encode()
tls_server = ThreadingHTTPServer(('127.0.0.1', 0), FixtureHandler)
tls_context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
tls_context.load_cert_chain(certificate, key)
tls_server.socket = tls_context.wrap_socket(tls_server.socket, server_side=True)
tls_thread = threading.Thread(target=tls_server.serve_forever, daemon=True)
tls_thread.start()

class Engine:
    def __init__(self, diagnostics=True):
        self.diagnostics = diagnostics

    def __enter__(self):
        self.socket, peer = socket.socketpair()
        self.socket.settimeout(15)
        # Assign the sole protocol descriptor before exec; the child receives no
        # URLs, HTML or cookie values on argv/environment.
        def prepare():
            os.dup2(peer.fileno(), 3)
            os.set_inheritable(3, True)
        self.log = (directory / 'helper.log').open('ab')
        environment = dict(os.environ, DARLING_NATIVE_WEBVIEW_DIAGNOSTIC_FILE=str(directory / 'engine-status.jsonl'))
        if not self.diagnostics:
            environment.pop('DARLING_NATIVE_WEBVIEW_DIAGNOSTIC_FILE', None)
        self.process = subprocess.Popen([helper], preexec_fn=prepare, close_fds=False, env=environment,
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=self.log)
        peer.close()
        return self

    def __exit__(self, *error):
        self.socket.close()
        try:
            self.process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()
            raise AssertionError('Engine did not exit after disconnect')
        finally:
            self.log.close()

    def send(self, opcode, data=b'', identifier=0, fragmented=False):
        frame = struct.pack('!III', len(data), opcode, identifier) + data
        if fragmented:
            for index in range(0, len(frame), 7):
                self.socket.sendall(frame[index:index + 7])
        else:
            self.socket.sendall(frame)

    def exact(self, count):
        result = b''
        while len(result) < count:
            part = self.socket.recv(count - len(result))
            assert part, 'Engine disconnected before its reply'
            result += part
        return result

    def receive(self):
        size, opcode, identifier = struct.unpack('!III', self.exact(12))
        assert size <= 16 * 1024 * 1024
        return opcode, identifier, self.exact(size)

    def create(self, embedding_parent=parent):
        self.send(1, struct.pack('!IIIIIQ', 10, embedding_parent, 600, 400, 0, 1), fragmented=True)
        opcode, _, payload = self.receive()
        assert opcode == 101
        return struct.unpack('!I', payload)[0]

    def finish_load(self):
        while True:
            opcode, identifier, payload = self.receive()
            if opcode in (102, 106):
                self.send(4, struct.pack('!I', 1), identifier)
            elif opcode == 103 and struct.unpack('!I', payload)[0] == 3:
                return
            else:
                assert opcode != 104, 'Local page failed to load'

def html_payload(html):
    base = b'http://127.0.0.1/'
    return struct.pack('!I', len(base)) + base + html

def png_chunk(kind, payload):
    return struct.pack('!I', len(payload)) + kind + payload + struct.pack('!I', zlib.crc32(kind + payload))

try:
    with Engine() as engine:
        child = engine.create()
        root, actual_parent, children, count = C.c_ulong(), C.c_ulong(), C.POINTER(C.c_ulong)(), C.c_uint()
        assert query_tree(display, child, C.byref(root), C.byref(actual_parent), C.byref(children), C.byref(count))
        if children:
            free(children)
        assert actual_parent.value == parent, 'Engine surface is not embedded'
        engine.send(3, html_payload(b'<!doctype html><body style="margin:0;background:white">'
            b'<div id="marker" style="width:160px;height:80px"></div><h1>Native WebKit bridge</h1>'
            b'<input type="email" id="typing" style="position:absolute;left:200px;top:100px;width:160px;height:30px"><script>document.querySelector("#marker").style.background='
            b'"rgb(17,131,221)";const field=document.querySelector("#typing");'
            b'field.addEventListener("focus",()=>document.querySelector("#marker").style.background="rgb(128,0,160)");'
            b'field.addEventListener("input",()=>{const marker=document.querySelector("#marker");'
            b'if(field.value==="z")marker.style.background="rgb(31,151,93)";'
            b'else if(field.value==="zabcdefghijklmnopqrstuvwxyz0123456789")marker.style.background="rgb(221,155,17)";'
            b'else marker.style.background="rgb(128,0,160)"});'
            b'Promise.reject(0);throw new Error("Owned fixture error")</script>'), fragmented=True)
        engine.finish_load()
        deadline = time.monotonic() + 3
        while True:
            records = [json.loads(line) for line in (directory / 'engine-status.jsonl').read_text().splitlines()]
            categories = {record['code'] for record in records if record['event'] == 18}
            structure = any(record['event'] == 25 and record['domain'] & 143 == 143 for record in records)
            rendered = any(record['event'] == 24 and record['code'] == 1024 and record['domain'] < 1024 for record in records)
            email_target = any(record['event'] == 29 and 200 < record['domain'] < 380
                and 100 < record['code'] < 140 for record in records)
            if categories == {0, 1, 2, 3} and structure and rendered and email_target:
                break
            assert time.monotonic() < deadline, 'Numeric script/render diagnostics missed a fixture event'
            time.sleep(0.02)
        observations = sum(record['event'] in (24, 25) for record in records)
        os.kill(engine.process.pid, signal.SIGWINCH)
        os.kill(engine.process.pid, signal.SIGUSR2)
        deadline = time.monotonic() + 3
        while True:
            records = [json.loads(line) for line in (directory / 'engine-status.jsonl').read_text().splitlines()]
            if sum(record['event'] in (24, 25) for record in records) >= observations + 2:
                break
            assert time.monotonic() < deadline, 'On-demand render diagnostics did not complete'
            time.sleep(0.02)
        # Verify the real content process, not just its controller, is sandboxed
        # and shares this test's resource limits. Read metadata only.
        group = Path('/proc/self/cgroup').read_text()
        cgroup_path = next(line.split(':', 2)[2] for line in group.splitlines() if line.startswith('0::'))
        limits = Path('/sys/fs/cgroup') / cgroup_path.lstrip('/')
        quota, period = (limits / 'cpu.max').read_text().split()
        assert quota != 'max' and 0 < int(quota) <= int(period), 'Native fixture exceeds one CPU'
        assert int((limits / 'memory.max').read_text()) <= 3 * 1024 ** 3
        content = []
        for process in Path('/proc').glob('[0-9]*'):
            try:
                if ((process / 'comm').read_text().strip() != 'WebKitWebProces' or
                        (process / 'cgroup').read_text() != group):
                    continue
                status = dict(line.split(':', 1) for line in (process / 'status').read_text().splitlines() if ':' in line)
                assert int(status['Seccomp']) == 2
                assert all(os.readlink(process / 'ns' / name) != os.readlink('/proc/self/ns/' + name)
                    for name in ('user', 'mnt', 'pid'))
                content.append(int(process.name))
            except (FileNotFoundError, ProcessLookupError):
                continue
        assert content, 'No sandboxed content process found'
        deadline = time.monotonic() + 10
        while True:
            image = get_image(display, child, 0, 0, 600, 400, C.c_ulong(-1).value, 2)
            if image and get_pixel(image, 20, 20) & 0xffffff == 0x1183dd:
                break
            if image:
                destroy_image(image)
            assert time.monotonic() < deadline, 'JavaScript marker did not render'
            time.sleep(0.05)
        geom_root, gx, gy = C.c_ulong(), C.c_int(), C.c_int()
        width, height, border, depth = C.c_uint(), C.c_uint(), C.c_uint(), C.c_uint()
        assert geometry(display, child, C.byref(geom_root), C.byref(gx), C.byref(gy),
            C.byref(width), C.byref(height), C.byref(border), C.byref(depth))
        assert (gx.value, gy.value) == (0, 0), 'Embedded child moved away from its origin: %d,%d' % (gx.value, gy.value)
        pixels = bytearray()
        for y in range(400):
            pixels.append(0)
            for column in range(600):
                pixel = get_pixel(image, column, y)
                pixels.extend(((pixel >> 16) & 255, (pixel >> 8) & 255, pixel & 255))
        destroy_image(image)
        (directory / 'render.png').write_bytes(b'\x89PNG\r\n\x1a\n' +
            png_chunk(b'IHDR', struct.pack('!IIBBBBB', 600, 400, 8, 2, 0, 0, 0)) +
            png_chunk(b'IDAT', zlib.compress(pixels)) + png_chunk(b'IEND', b''))
        # A child drawable can contain pixels while its compositor scene is
        # blank. Verify the actual private Weston output when that backend runs.
        if os.environ.get('ORIEL_WESTON_SCREENSHOOTER'):
            deadline = time.monotonic() + 8
            with tempfile.TemporaryDirectory(dir=directory, prefix='scene-') as scene_directory:
                scene_directory = Path(scene_directory)
                while True:
                    subprocess.run([os.environ['ORIEL_WESTON_SCREENSHOOTER']], cwd=scene_directory,
                        check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
                    scene = max(scene_directory.glob('wayland-screenshot*.png'), key=lambda p: p.stat().st_mtime_ns)
                    marked = int(subprocess.check_output([os.environ['ORIEL_SCENE_PIXELS'],
                        str(scene), '0x1183dd'], text=True))
                    shutil.copy2(scene, directory / 'compositor-render.png')
                    if marked >= 10000:
                        break
                    assert time.monotonic() < deadline, 'Embedded browser is blank in the compositor scene'
                    time.sleep(0.1)
        if xtst:
            # Input goes only to this runner-owned X server and embedded fixture.
            pointer_x, pointer_y, pointer_child = C.c_int(), C.c_int(), C.c_ulong()
            assert translate(display, child, root_window(display), 220, 115,
                C.byref(pointer_x), C.byref(pointer_y), C.byref(pointer_child))
            # Activate the fixture toplevel, then require the click itself to focus
            # its DOM input; never force keyboard focus onto the embedded child.
            focus_window(display, parent, 2, 0)
            assert fake_motion(display, 0, pointer_x.value, pointer_y.value, 0)
            assert fake_button(display, 1, True, 0) and fake_button(display, 1, False, 0)
            sync(display, False)
            cursor_root, cursor_child = C.c_ulong(), C.c_ulong()
            cursor_x, cursor_y, window_x, window_y, pointer_mask = C.c_int(), C.c_int(), C.c_int(), C.c_int(), C.c_uint()
            moved = query_pointer(display, root_window(display), C.byref(cursor_root), C.byref(cursor_child),
                C.byref(cursor_x), C.byref(cursor_y), C.byref(window_x), C.byref(window_y), C.byref(pointer_mask))
            assert (moved and (cursor_x.value, cursor_y.value) ==
                (pointer_x.value, pointer_y.value)), 'Synthetic pointer did not move on the private X server'

            def await_marker(color, message):
                deadline = time.monotonic() + 5
                while True:
                    image = get_image(display, child, 20, 20, 1, 1, C.c_ulong(-1).value, 2)
                    matched = image and get_pixel(image, 0, 0) & 0xffffff == color
                    if image:
                        destroy_image(image)
                    if matched:
                        return
                    assert time.monotonic() < deadline, message
                    time.sleep(0.02)

            await_marker(0x8000a0, 'Pointer click did not focus the embedded input')
            actual_focus, focus_mode = C.c_ulong(), C.c_int()
            get_focus(display, C.byref(actual_focus), C.byref(focus_mode))
            assert actual_focus.value == child, 'Keyboard focus remained outside the embedded browser'
            typing_start = time.monotonic()
            typed_key = keycode(display, ord('z'))
            assert typed_key and fake_key(display, typed_key, True, 0) and fake_key(display, typed_key, False, 0)
            sync(display, False)
            await_marker(0x1f975d, 'Keyboard input did not reach the embedded DOM')
            first_key_ms = (time.monotonic() - typing_start) * 1000
            typing_start = time.monotonic()
            text = 'abcdefghijklmnopqrstuvwxyz0123456789'
            for character in text:
                typed_key = keycode(display, ord(character))
                assert typed_key and fake_key(display, typed_key, True, 0) and fake_key(display, typed_key, False, 0)
            sync(display, False)
            await_marker(0xdd9b11, 'Rapid typing lost or reordered input in the embedded DOM')
            batch_ms = (time.monotonic() - typing_start) * 1000
            (directory / 'input-result.json').write_text(json.dumps(dict(
                pointer_focus=True, keyboard_input=True, characters=1 + len(text),
                first_key_ms=round(first_key_ms, 2), batch_ms=round(batch_ms, 2))) + '\n')
        # A denied redirect must not reach the local HTTP endpoint.
        engine.send(3, html_payload(b'<script>location.href="' + base_uri + b'/blocked"</script>'))
        while True:
            opcode, identifier, payload = engine.receive()
            if opcode in (102, 106):
                uri_length = struct.unpack('!I', payload[4:8])[0] if opcode == 102 else 0
                cancel = opcode == 102 and payload[12:12 + uri_length] == base_uri + b'/blocked'
                engine.send(4, struct.pack('!I', not cancel), identifier)
                if cancel:
                    break
        # An OAuth-style HTTP redirect must also consult policy before fetching
        # its callback. The JavaScript redirect above does not exercise this path.
        callback_navigation = 0x23122
        engine.send(2, base_uri + b'/redirect-callback', identifier=callback_navigation)
        callback_cancelled = False
        while not callback_cancelled:
            opcode, identifier, payload = engine.receive()
            if opcode in (102, 106):
                uri_length = struct.unpack('!I', payload[4:8])[0] if opcode == 102 else 0
                callback_cancelled = (opcode == 102 and
                    payload[12:12 + uri_length] == base_uri + b'/callback?code=owned-fixture-only')
                engine.send(4, struct.pack('!I', not callback_cancelled), identifier)
            elif (opcode == 103 and identifier == callback_navigation
                  and struct.unpack('!I', payload)[0] == 3):
                assert False, 'HTTP callback loaded without cancellable action policy'
        cancelled_failure = False
        while True:
            opcode, identifier, payload = engine.receive()
            if opcode == 104 and identifier == callback_navigation:
                assert struct.unpack('!II', payload)[0] == 5
                cancelled_failure = True
            elif (opcode == 103 and identifier == callback_navigation
                  and struct.unpack('!I', payload)[0] == 3):
                assert cancelled_failure, 'Cancelled callback did not terminate its load'
                break
        # Completing another load provides a barrier after the cancel command.
        uri = base_uri + b'/allowed'
        name, value = b'X-Fixture', b'header-pass-through'
        request = (struct.pack('!II', len(uri), 1) + uri +
            struct.pack('!II', len(name), len(value)) + name + value)
        engine.send(11, b'OrielNativeFixture/1.0')
        engine.send(7, request, fragmented=True)
        engine.finish_load()
        assert '/allowed' in requests and '/blocked' not in requests
        assert '/callback?code=owned-fixture-only' not in requests
        assert 'header-pass-through' in header_seen
        assert ('/allowed', True) in application_agent_seen
        engine.send(11, b'')
        engine.send(2, base_uri + b'/default-user-agent')
        engine.finish_load()
        assert ('/default-user-agent', False) in application_agent_seen
        records = [json.loads(line) for line in (directory / 'engine-status.jsonl').read_text().splitlines()]
        assert any(record['event'] == 19 and record['domain'] == 200 and record['code'] == 1
            for record in records), 'HTTP response metadata missing'
        assert any(record['event'] == 20 and record['code'] == 1 for record in records), 'HTTP scheme metadata missing'
        assert any(record['event'] == 21 for record in records), 'Subresource failure metadata missing'
        assert any(record['event'] == 22 and record['domain'] == 200 for record in records), 'Resource response metadata missing'
        engine.send(5, struct.pack('!II', 460, 320))
        deadline = time.monotonic() + 5
        while True:
            geom_root, gx, gy = C.c_ulong(), C.c_int(), C.c_int()
            width, height, border, depth = C.c_uint(), C.c_uint(), C.c_uint(), C.c_uint()
            assert geometry(display, child, C.byref(geom_root), C.byref(gx), C.byref(gy),
                C.byref(width), C.byref(height), C.byref(border), C.byref(depth))
            if (width.value, height.value) == (460, 320):
                break
            assert time.monotonic() < deadline, 'Engine did not resize'
            time.sleep(0.02)
        engine.send(6)
        assert engine.process.wait(timeout=10) == 0

    if xtst:
        restored_focus, focus_mode = C.c_ulong(), C.c_int()
        get_focus(display, C.byref(restored_focus), C.byref(focus_mode))
        assert restored_focus.value == parent, 'Closing the browser did not restore outer-window focus'

    with Engine(diagnostics=False) as engine:
        child = engine.create()
        for path, color in ((b'/paint-one', 0x1183dd), (b'/paint-two', 0xdd9b11)):
            origin = base_uri if path == b'/paint-one' else base_uri.replace(b'127.0.0.1', b'localhost')
            engine.send(2, origin + path)
            engine.finish_load()
            deadline = time.monotonic() + 5
            while True:
                image = get_image(display, child, 20, 20, 1, 1, C.c_ulong(-1).value, 2)
                matched = image and get_pixel(image, 0, 0) & 0xffffff == color
                if image:
                    destroy_image(image)
                if matched:
                    break
                assert time.monotonic() < deadline, 'Completed navigation did not paint its animated page'
                time.sleep(0.02)
        engine.send(6)
        assert engine.process.wait(timeout=10) == 0

    # parent 0 gives the view a window of its own (Wayland clients cannot embed it),
    # hidden until DW_VISIBLE. Transient-for handles are ignored by an X11 helper; embedded views reject both.
    def top_windows():
        root, actual_parent, children, count = C.c_ulong(), C.c_ulong(), C.POINTER(C.c_ulong)(), C.c_uint()
        assert query_tree(display, root_window(display), C.byref(root), C.byref(actual_parent),
            C.byref(children), C.byref(count))
        result = {children[index] for index in range(count.value)}
        if children:
            free(children)
        return result

    def viewable(window):
        attributes = (C.c_int * 64)()
        return get_attributes(display, window, attributes) and attributes[23] == 2

    before = top_windows()
    with Engine(diagnostics=False) as engine:
        assert engine.create(0) == 0, 'An own window was reported as an embedded child'
        engine.send(12, b'')
        engine.send(12, b'fixture-handle')
        engine.send(2, base_uri + b'/paint-two')
        engine.finish_load()
        sync(display, False)
        assert not any(viewable(window) for window in top_windows() - before), 'Own window shown before DW_VISIBLE'
        engine.send(13, struct.pack('!I', 1))
        deadline = time.monotonic() + 5
        while True:
            sync(display, False)
            shown = [window for window in top_windows() - before if viewable(window)]
            if shown:
                break
            assert time.monotonic() < deadline, 'DW_VISIBLE did not show the own window'
            time.sleep(0.02)
        engine.send(13, struct.pack('!I', 0))
        deadline = time.monotonic() + 5
        while any(viewable(window) for window in shown):
            assert time.monotonic() < deadline, 'DW_VISIBLE 0 did not hide the own window'
            time.sleep(0.02)
            sync(display, False)
        engine.send(13, struct.pack('!I', 2))
        assert engine.process.wait(timeout=10) == 1
    for opcode, payload in ((12, b'handle'), (13, struct.pack('!I', 1))):
        with Engine(diagnostics=False) as engine:
            engine.create()
            engine.send(opcode, payload)
            assert engine.process.wait(timeout=10) == 1
    with Engine(diagnostics=False) as engine:
        engine.create(0)
        engine.send(12, b'x' * 257)
        assert engine.process.wait(timeout=10) == 1

    hidden_parent = create_window(display, root_window(display), 0, 0, 640, 480, 0, 0, 0)
    sync(display, False)
    try:
        with Engine(diagnostics=False) as engine:
            child = engine.create(hidden_parent)
            engine.send(2, base_uri + b'/paint-two')
            engine.finish_load()
            time.sleep(1)
            map_window(display, hidden_parent)
            sync(display, False)
            deadline = time.monotonic() + 5
            while True:
                image = get_image(display, child, 20, 20, 1, 1, C.c_ulong(-1).value, 2)
                matched = image and get_pixel(image, 0, 0) & 0xffffff == 0xdd9b11
                if image:
                    destroy_image(image)
                if matched:
                    break
                assert time.monotonic() < deadline, 'Page loaded while hidden did not paint after its parent mapped'
                time.sleep(0.02)
            engine.send(6)
            assert engine.process.wait(timeout=10) == 0
    finally:
        destroy_window(display, hidden_parent)

    with Engine() as engine:
        engine.create()
        if os.environ.get('ORIEL_WEBVIEW_PUBLIC_TLS') == '1':
            engine.send(2, b'https://example.com/')
            engine.finish_load()
        engine.send(2, ('https://127.0.0.1:%d/tls-untrusted' % tls_server.server_port).encode())
        while True:
            opcode, identifier, payload = engine.receive()
            if opcode in (102, 106):
                engine.send(4, struct.pack('!I', 1), identifier)
            elif opcode == 104:
                kind, code = struct.unpack('!Ii', payload)
                assert code != 0, 'TLS provider unavailable'
                assert kind != 5, 'Certificate rejection was reported as user cancellation'
                break
        assert '/tls-untrusted' not in requests
        engine.send(6)
        assert engine.process.wait(timeout=10) == 0
    statuses = [json.loads(row) for row in (directory / 'engine-status.jsonl').read_text().splitlines()]
    assert any(row['event'] == 5 and row['domain'] == 3 and row['code'] & 1 for row in statuses), \
        'Unknown certificate authority was not rejected'
    with Engine() as engine:
        engine.socket.sendall(struct.pack('!III', 16 * 1024 * 1024 + 1, 1, 0))
        assert engine.process.wait(timeout=10) == 1
    with Engine() as engine:
        engine.create()
        engine.send(3, struct.pack('!I', 100) + b'short')
        assert engine.process.wait(timeout=10) == 1
    with Engine() as engine:
        engine.create()
        uri = base_uri + b'/invalid-header'
        name, value = b'X-Fixture', b'rejected\r\nInjected: value'
        engine.send(7, struct.pack('!II', len(uri), 1) + uri +
            struct.pack('!II', len(name), len(value)) + name + value)
        assert engine.process.wait(timeout=10) == 1
        assert '/invalid-header' not in requests
    with Engine() as engine:
        engine.create()
        # Disconnect while navigation waits for its asynchronous policy reply.
        engine.send(2, b'data:text/html,pending-policy')
        while engine.receive()[0] != 102:
            pass
    assert engine.process.returncode == 0
    result = dict(embedded=True, javascript_rendered=True, numeric_script_diagnostics=True,
        render_state_diagnostics=True,
        redirect_cancelled=True, http_callback_cancelled=True, uri_loaded=True, malformed_rejected=True,
        pending_disconnect_clean=True, resized=True, headers_preserved=True, untrusted_tls_rejected=True,
        animated_navigation_painted=True, own_window=True, sandboxed=True, resource_limits=True)
    if xtst:
        result.update(pointer_focus=True, keyboard_input=True, focus_return=True)
    print(json.dumps(result))
finally:
    refused_socket.close()
    tls_server.shutdown()
    tls_server.server_close()
    tls_thread.join(timeout=5)
    server.shutdown()
    server.server_close()
    thread.join(timeout=5)
    destroy_window(display, parent)
    close_display(display)
    set_error_handler(previous_error_handler)
