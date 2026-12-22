#!/usr/bin/env python3
"""Exercise IPC and D-Bus callbacks without a real browser or desktop changes."""
import fcntl
import os
from pathlib import Path
import resource
import select
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import time

resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
broker, peer = map(str, map(Path, sys.argv[1:3]))
if '--inside' not in sys.argv:
    with tempfile.TemporaryDirectory(prefix='pomlet-auth-bus-') as temporary:
        config = Path(temporary) / 'bus.conf'
        config.write_text('<busconfig><type>session</type><listen>unix:tmpdir=' + temporary +
            '</listen><policy context="default"><allow own="*"/><allow send_destination="*"/>'
            '<allow send_destination="*" send_requested_reply="false"/>'
            '<allow receive_sender="*"/><allow receive_sender="*" receive_requested_reply="false"/>'
            '</policy></busconfig>')
        environment = dict(os.environ)
        environment.pop('POMLET_AUTH_BUS_ADDRESS', None)
        subprocess.run(['dbus-run-session', '--config-file=' + str(config), '--', sys.executable,
            __file__, broker, peer, '--inside'], env=environment, check=True, timeout=35)
    sys.exit(0)


class Client:
    def __init__(self, path):
        self.socket = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.socket.settimeout(4)
        self.socket.connect(str(path))

    def send(self, opcode, payload=b'', identifier=7, fragmented=False):
        frame = struct.pack('!III', len(payload), opcode, identifier) + payload
        if fragmented:
            for offset in range(0, len(frame), 3):
                self.socket.sendall(frame[offset:offset + 3])
        else:
            self.socket.sendall(frame)

    def start(self, path='success', flags=0, scheme=b'pomlet-auth', url=None):
        url = url if url is not None else ('https://example.test/' + path).encode()
        payload = struct.pack('!IIIII', 1, flags, 0, len(url), len(scheme)) + url + scheme
        self.send(1, payload, fragmented=True)

    def exact(self, count):
        result = b''
        while len(result) < count:
            part = self.socket.recv(count - len(result))
            assert part, 'Broker disconnected unexpectedly'
            result += part
        return result

    def receive(self):
        length, opcode, identifier = struct.unpack('!III', self.exact(12))
        assert identifier == 7 and length <= 128 * 1024
        payload = self.exact(length)
        return opcode, struct.unpack('!I', payload[:4])[0], payload[4:]

    def close(self):
        self.socket.close()


def command(mode, success=True):
    result = subprocess.run([peer, mode], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=5)
    assert (result.returncode == 0) == success
    return result.stdout


def stats():
    return tuple(map(int, command('--stats').split()))


def wait_stats(index, minimum):
    deadline = time.monotonic() + 3
    while stats()[index] < minimum:
        assert time.monotonic() < deadline, 'Expected portal operation was not observed'
        time.sleep(0.02)


with tempfile.TemporaryDirectory(prefix='pomlet-auth-session-') as temporary:
    root = Path(temporary)
    applications = root / 'data/applications'
    configuration = root / 'config'
    applications.mkdir(parents=True)
    configuration.mkdir()
    (applications / 'org.pomlet.Authentication.desktop').write_text(
        '[Desktop Entry]\nType=Application\nName=Pomlet fixture\n'
        'DBusActivatable=true\nExec=' + broker + ' --callback-service\n'
        'MimeType=x-scheme-handler/pomlet-auth;\n')
    (configuration / 'mimeapps.list').write_text(
        '[Default Applications]\nx-scheme-handler/pomlet-auth=org.pomlet.Authentication.desktop;\n')
    os.environ.update(XDG_DATA_HOME=str(root / 'data'), XDG_DATA_DIRS=str(root / 'data'),
        XDG_CONFIG_HOME=str(configuration), XDG_CONFIG_DIRS=str(configuration))
    listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    endpoint = root / 'session.sock'
    listener.bind(str(endpoint))
    listener.listen(32)
    duplicate = fcntl.fcntl(listener.fileno(), fcntl.F_DUPFD_CLOEXEC, 10)
    portal = subprocess.Popen([peer], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    child = None
    clients = []
    try:
        assert select.select([portal.stdout], [], [], 5)[0]
        assert portal.stdout.readline().strip() == 'POMLET_TEST_PORTAL_READY'
        child = subprocess.Popen([broker, '--serve'], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            text=True, close_fds=False, preexec_fn=lambda: os.dup2(duplicate, 3, inheritable=True))
        assert select.select([child.stdout], [], [], 5)[0]
        assert child.stdout.readline().strip() == 'POMLET_AUTH_SESSION_READY'
        collision = subprocess.run([broker, '--callback-service'], stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, timeout=3)
        assert collision.returncode == 3 and not collision.stderr

        def connect(path=endpoint):
            client = Client(path)
            clients.append(client)
            return client

        # Every further broker queues for the name, and the owner hands it callbacks it has no session for.
        queued = []
        for index in range(3):
            path = root / f'queued-{index}.sock'
            server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            server.bind(str(path))
            server.listen(4)
            process = subprocess.Popen([broker, '--serve'], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                text=True, close_fds=False,
                preexec_fn=lambda fd=server.fileno(): os.dup2(fd, 3, inheritable=True))
            queued.append((process, server, path))
            assert select.select([process.stdout], [], [], 5)[0]
            assert process.stdout.readline().strip() == 'POMLET_AUTH_SESSION_READY'
        try:
            a = connect(queued[-1][2])
            a.start()
            assert a.receive() == (101, 0, b'')
            command('--callback-good')
            assert a.receive() == (102, 0, b'pomlet-auth://done?code=owned-only')
            command('--callback-good', success=False)
            a.close()
        finally:
            for process, server, _ in queued:
                process.terminate()
                process.wait(timeout=5)
                server.close()
        assert all(process.returncode == 0 and not process.stderr.read() for process, _, _ in queued)
        print('AUTH BROKER PASS callbacks reach the session of a queued broker')

        # Any number of applications may hold a connection at once.
        many = [connect() for _ in range(24)]
        for client in many:
            client.start(flags=1)
        assert all(client.receive() == (101, 2, b'') for client in many)
        for client in many:
            client.close()
        print('AUTH BROKER PASS 24 clients at once')

        a = connect()
        a.start()
        assert a.receive() == (101, 0, b'')
        command('--callback-bad', success=False)
        command('--callback-good')
        assert a.receive() == (102, 0, b'pomlet-auth://done?code=owned-only')
        command('--callback-good', success=False)
        a.close()
        print('AUTH BROKER PASS fragmented start, callback matching, one completion')
        a = connect()
        a.start(scheme=b'POMLET-AUTH')
        assert a.receive() == (101, 0, b'')
        command('--callback-good')
        assert a.receive() == (102, 0, b'pomlet-auth://done?code=owned-only')
        a.close()
        print('AUTH BROKER PASS case-insensitive callback scheme registration')
        a = connect()
        a.start()
        assert a.receive() == (101, 0, b'')
        command('--callback-desktop')
        assert a.receive() == (102, 0, b'pomlet-auth://done?code=owned-only')
        a.close()
        print('AUTH BROKER PASS actual desktop D-Bus URI dispatch without argv placeholders')

        for flags, scheme, url, expected in [(1, b'pomlet-auth', None, 2),
                (0, b'https', None, 3), (0, b'pomlet-auth', b'http://example.test/', 3),
                (0, b'unregistered-auth', None, 1)]:
            a = connect()
            a.start(flags=flags, scheme=scheme, url=url)
            assert a.receive() == (101, expected, b'')
            a.close()
        print('AUTH BROKER PASS ephemeral, invalid and unregistered requests rejected')

        a = connect()
        a.start()
        assert a.receive() == (101, 0, b'')
        b = connect()
        b.start()
        assert b.receive() == (101, 4, b'')
        b.close()
        previous_closed = stats()[1]
        a.send(2)
        assert a.receive() == (102, 1, b'')
        wait_stats(1, previous_closed + 1)
        a.close()
        print('AUTH BROKER PASS busy and cancellation')

        previous_open, previous_closed = stats()
        a = connect()
        a.start(path='hold')
        wait_stats(0, previous_open + 1)
        a.close()
        wait_stats(1, previous_closed + 1)
        for path in ['deny', 'fail']:
            a = connect()
            a.start(path=path)
            assert a.receive() == (101, 1, b'')
            a.close()
        print('AUTH BROKER PASS disconnect, portal denial and failure')

        a = connect()
        a.start(path='early')
        assert a.receive() == (101, 0, b'')
        assert a.receive() == (102, 0, b'pomlet-auth://done?code=owned-only')
        a.close()
        a = connect()
        a.socket.sendall(struct.pack('!III', 128 * 1024 + 1, 1, 7))
        assert a.socket.recv(1) == b''
        a.close()
        print('AUTH BROKER PASS early callback and oversized frame isolation')

        portal.terminate()
        portal.wait(timeout=3)
        a = connect()
        a.start()
        assert a.receive() == (101, 1, b'')
        a.close()
        print('AUTH BROKER PASS absent portal')
    finally:
        for client in clients:
            client.close()
        for process in [child, portal]:
            if process is not None and process.poll() is None:
                process.terminate()
                process.wait(timeout=5)
        os.close(duplicate)
        listener.close()
    assert child.returncode == 0
    assert not child.stderr.read(), 'Broker emitted unexpected diagnostics'
    inactive = subprocess.Popen([broker, '--callback-service'], stdout=subprocess.PIPE,
        stderr=subprocess.PIPE, text=True)
    try:
        assert select.select([inactive.stdout], [], [], 5)[0]
        assert inactive.stdout.readline().strip() == 'POMLET_AUTH_SESSION_READY'
        command('--callback-good', success=False)
        inactive.wait(timeout=7)
        assert inactive.returncode == 0 and not inactive.stderr.read()
    finally:
        if inactive.poll() is None:
            inactive.terminate()
            inactive.wait(timeout=3)
    print('AUTH BROKER PASS name ownership and inert activation fallback')
    death_socket = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    death_socket.bind(str(root / 'death.sock'))
    death_socket.listen(1)
    inherited = fcntl.fcntl(death_socket.fileno(), fcntl.F_DUPFD_CLOEXEC, 10)
    script = ('import os,subprocess,sys,time;'
        'p=subprocess.Popen([sys.argv[1],"--serve"],close_fds=False,'
        'preexec_fn=lambda:os.dup2(int(sys.argv[2]),3,inheritable=True));'
        'print("CHILD",p.pid,flush=True);time.sleep(20)')
    middle = subprocess.Popen([sys.executable, '-c', script, broker, str(inherited)],
        pass_fds=(inherited,), stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    descriptor = None
    try:
        ready, child_pid, buffered = False, None, b''
        deadline = time.monotonic() + 5
        while not ready or child_pid is None:
            assert time.monotonic() < deadline and select.select([middle.stdout], [], [], 1)[0]
            block = os.read(middle.stdout.fileno(), 4096)
            assert block, 'Owned broker did not become ready'
            buffered += block
            while b'\n' in buffered:
                line, buffered = buffered.split(b'\n', 1)
                if line.startswith(b'CHILD '):
                    child_pid = int(line.split()[1])
                elif line == b'POMLET_AUTH_SESSION_READY':
                    ready = True
        assert ready and child_pid
        descriptor = os.pidfd_open(child_pid)
        middle.terminate()
        middle.wait(timeout=3)
        # Sessions share a serving broker, so it outlives the one that started it.
        assert not select.select([descriptor], [], [], 2)[0], 'Serving broker exited with its parent'
        os.kill(child_pid, signal.SIGTERM)
        assert select.select([descriptor], [], [], 5)[0], 'Serving broker ignored SIGTERM'
    finally:
        if middle.poll() is None:
            middle.terminate()
            middle.wait(timeout=3)
        if descriptor is not None:
            os.close(descriptor)
        os.close(inherited)
        death_socket.close()
    print('AUTH BROKER PASS serving broker outlives its parent and stops on SIGTERM')
print('AUTH BROKER COMPLETE synthetic browser service only')
