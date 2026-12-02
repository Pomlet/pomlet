#!/usr/bin/env python3
"""Verify session sharing/isolation and persistence using disposable cookies."""
import ctypes as C
import fcntl
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import select
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time

helper, library, output_directory, unused_certificate, unused_key = sys.argv[1:6]
output = Path(output_directory)
output.mkdir(parents=True, exist_ok=True)
x = C.CDLL(library)
for name, result, arguments in [
    ('XOpenDisplay', C.c_void_p, [C.c_char_p]),
    ('XDefaultRootWindow', C.c_ulong, [C.c_void_p]),
    ('XCreateSimpleWindow', C.c_ulong, [C.c_void_p, C.c_ulong, C.c_int, C.c_int, C.c_uint, C.c_uint, C.c_uint, C.c_ulong, C.c_ulong]),
    ('XMapWindow', C.c_int, [C.c_void_p, C.c_ulong]),
    ('XDestroyWindow', C.c_int, [C.c_void_p, C.c_ulong]),
    ('XCloseDisplay', C.c_int, [C.c_void_p]),
    ('XSync', C.c_int, [C.c_void_p, C.c_int]),
]:
    function = getattr(x, name)
    function.restype, function.argtypes = result, arguments

display = x.XOpenDisplay(None)
assert display
parent = x.XCreateSimpleWindow(display, x.XDefaultRootWindow(display), 0, 0, 640, 480, 0, 0, 0)
x.XMapWindow(display, parent)
x.XSync(display, False)
observed = []
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        observed.append((self.path, self.headers.get('Cookie', '')))
        self.send_response(200)
        if self.path == '/set-ephemeral':
            self.send_header('Set-Cookie', 'fixture=shared; Max-Age=3600; Path=/')
        if self.path == '/set-persistent':
            self.send_header('Set-Cookie', 'persistent_fixture=retained; Max-Age=3600; Path=/')
        body = b'<!doctype html><h1>Store fixture</h1>'
        self.send_header('Content-Type', 'text/html')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *args):
        pass
server = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
thread = threading.Thread(target=server.serve_forever, daemon=True)
thread.start()

class Client:
    def __init__(self, endpoint):
        self.socket = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.socket.settimeout(15)
        self.socket.connect(str(endpoint))
    def send(self, opcode, payload=b'', identifier=0):
        self.socket.sendall(struct.pack('!III', len(payload), opcode, identifier) + payload)
    def exact(self, length):
        data = b''
        while len(data) < length:
            part = self.socket.recv(length - len(data))
            assert part, 'Native connection closed'
            data += part
        return data
    def receive(self):
        length, opcode, identifier = struct.unpack('!III', self.exact(12))
        assert length <= 16 * 1024 * 1024
        return opcode, identifier, self.exact(length)
    def lease(self, token, persistent=False):
        self.send(9, struct.pack('!IIQ', 11, persistent, token))
    def clear(self, mask, since=0):
        self.send(10, struct.pack('!IQ', mask, since), 73)
        opcode, identifier, payload = self.receive()
        assert opcode == 108 and identifier == 73, 'Missing store removal acknowledgement'
        return struct.unpack('!I', payload)[0]
    def create(self, token, persistent=False):
        self.send(1, struct.pack('!IIIIIQ', 11, parent, 600, 400, persistent, token))
        assert self.receive()[0] == 101
    def load(self, path):
        self.send(2, ('http://127.0.0.1:%d%s' % (server.server_port, path)).encode())
        while True:
            opcode, identifier, payload = self.receive()
            if opcode in (102, 106):
                self.send(4, struct.pack('!I', 1), identifier)
            elif opcode == 103 and struct.unpack('!I', payload)[0] == 3:
                break
            else:
                assert opcode != 104, 'Fixture HTTP load failed'
        assert observed and observed[-1][0] == path
        return observed[-1][1]
    def close(self):
        self.socket.close()

clients = []
with tempfile.TemporaryDirectory(prefix='pomlet-store-fixture-') as temporary:
    temporary = Path(temporary)
    endpoint, data = temporary / 'engine.sock', temporary / 'data'
    data.mkdir(mode=0o700)
    broker = None
    def start():
        # Like the launcher: the helper serves the listening socket on fd 3 and holds the profile lock on fd 4.
        endpoint.unlink(missing_ok=True)
        listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        listener.bind(str(endpoint)); listener.listen()
        lock = os.open(data / 'host.lock', os.O_RDWR | os.O_CREAT | os.O_CLOEXEC, 0o600)
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        def prepare():
            os.dup2(listener.fileno(), 3)
            os.dup2(lock, 4)
        child = subprocess.Popen([helper, '--serve', str(data)], preexec_fn=prepare, close_fds=False,
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=(output / 'broker.log').open('ab'), text=True)
        listener.close(); os.close(lock)
        assert select.select([child.stdout], [], [], 10)[0], 'Helper readiness expired'
        assert child.stdout.readline().strip() == 'NATIVE_WEBVIEW_ENGINE_READY', 'Helper failed to start'
        return child
    def stop():
        if broker is not None:
            broker.terminate()
            broker.wait(timeout=8)
            assert broker.returncode == 0
    def view(token, persistent=False):
        client = Client(endpoint)
        clients.append(client)
        client.create(token, persistent)
        return client
    def lease(token, persistent=False):
        client = Client(endpoint)
        clients.append(client)
        client.lease(token, persistent)
        return client
    try:
        broker = start()
        owner = lease(1)
        a = view(1)
        a.load('/set-ephemeral')
        b = view(1)
        assert 'fixture=shared' in b.load('/same'), 'The same store did not share cookies'
        isolated = view(2)
        assert 'fixture=shared' not in isolated.load('/isolated'), 'Distinct ephemeral stores leaked cookies'
        isolated.load('/set-ephemeral')
        assert owner.clear(1) == 0
        assert 'fixture=shared' in b.load('/after-cache-clear'), 'Cache removal cleared cookies'
        assert owner.clear(8, int((time.time() + 3600) * 1000000)) == 0
        assert 'fixture=shared' in b.load('/after-future-clear'), 'Future removal cleared cookies'
        assert owner.clear(8) == 0
        assert 'fixture=shared' not in b.load('/after-cookie-clear'), 'Cookie removal did not clear the selected store'
        assert 'fixture=shared' in isolated.load('/other-store-after-clear'), 'Cookie removal crossed store boundaries'
        a.load('/set-ephemeral')
        a.close(); b.close()
        later = view(1)
        assert 'fixture=shared' in later.load('/owner-alive'), 'Store lost cookies while its owner remained alive'
        later.close(); owner.close()
        # FIFO processing on a fresh owner connection follows removal of the old
        # sockets; use a new store identity for the privacy boundary assertion.
        fresh = view(3)
        assert 'fixture=shared' not in fresh.load('/fresh')
        ending = view(9)
        ending.load('/set-ephemeral')
        ending.send(6)
        assert ending.socket.recv(1) == b'', 'View close was not acknowledged'
        ending.close()
        reused = view(9)
        assert 'fixture=shared' not in reused.load('/closed-view'), 'Closed view retained its ephemeral store'
        pending_owner = lease(10)
        pending_view = view(10)
        pending_view.load('/set-ephemeral')
        pending_view.send(6)
        assert pending_view.socket.recv(1) == b''
        pending_view.close()
        pending_owner.send(10, struct.pack('!IQ', 8, 0), 75)
        pending_owner.send(6)
        # A store-only close disconnects; an already queued completion may
        # precede EOF. No operation may retain the ephemeral session afterward.
        while pending_owner.socket.recv(64):
            pass
        pending_owner.close()
        assert 'fixture=shared' not in view(10).load('/cancelled-removal-store')
        malformed = Client(endpoint)
        malformed.socket.sendall(struct.pack('!III', 16 * 1024 * 1024 + 1, 1, 0))
        assert malformed.socket.recv(1) == b'', 'Malformed client was not disconnected'
        malformed.close()
        invalid_store = Client(endpoint)
        invalid_store.send(9, struct.pack('!IIQ', 11, 0xffffffff, 0))
        assert invalid_store.socket.recv(1) == b'', 'Invalid persistence flag was accepted'
        invalid_store.close()
        survivor = view(4)
        survivor.load('/after-malformed-client')
        default_owner = lease(0, True)
        persistent = view(0, True)
        persistent.load('/set-persistent')
        sibling = view(0, True)
        assert 'persistent_fixture=retained' in sibling.load('/persistent-sibling')
        assert default_owner.clear(8, int((time.time() - 3600) * 1000000)) == 2
        assert 'persistent_fixture=retained' in sibling.load('/unsupported-range'), 'Unsupported removal erased persistent cookies'
        invalid_clear = lease(8)
        invalid_clear.send(10, struct.pack('!IQ', 1 << 31, 0), 74)
        assert invalid_clear.socket.recv(1) == b'', 'Unknown removal mask was accepted'
        assert 'persistent_fixture=retained' not in isolated.load('/separate-from-default')
        for client in clients:
            client.close()
        clients.clear()
        stop()
        broker = start()
        lease(0, True)
        restored = view(0, True)
        assert 'persistent_fixture=retained' in restored.load('/after-restart'), 'Persistent cookie did not survive restart'
        after_restart = view(1)
        assert 'fixture=shared' not in after_restart.load('/ephemeral-after-restart')
        print('Native stores: shared=1 isolated=1 leaseLifetime=1 persistent=1 restarted=1 malformedIsolation=1', flush=True)
    finally:
        for client in clients:
            client.close()
        stop()
        server.shutdown(); server.server_close(); thread.join(timeout=5)
        x.XDestroyWindow(display, parent); x.XCloseDisplay(display)
