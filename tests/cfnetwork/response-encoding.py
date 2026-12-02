#!/usr/bin/env python3
"""Run the native response decoder against controlled local HTTP responses."""

import gzip
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import uuid
import zlib


PAYLOAD = b'pomlet compressed response\n' * 1024
GZIP = gzip.compress(PAYLOAD, mtime=0)


def responses():
    return {
        'identity': (None, PAYLOAD),
        'gzip': ('gzip', GZIP),
        'deflate': ('deflate', zlib.compress(PAYLOAD)),
        'gzip-bytewise': ('gzip', GZIP),
        'gzip-empty': ('gzip', gzip.compress(b'', mtime=0)),
        'gzip-members': ('gzip', gzip.compress(PAYLOAD[:4096], mtime=0) + gzip.compress(PAYLOAD[4096:], mtime=0)),
        'gzip-invalid': ('gzip', b'not a gzip stream'),
        'gzip-truncated': ('gzip', GZIP[:-8]),
        'unknown': ('pomlet-unsupported', PAYLOAD),
    }


def main():
    repo = Path(__file__).resolve().parents[2]
    config_home = Path(os.environ.get('XDG_CONFIG_HOME', Path.home() / '.config'))
    profile = Path(os.environ.get('POMLET_TEST_PROFILE', config_home / 'pomlet/appkit-test.json'))
    container = json.loads(profile.read_text())['runtime']['container']
    directory = '/tmp/pomlet-response-encoding-' + uuid.uuid4().hex
    server = None
    server_pid = None
    try:
        subprocess.run(['podman', 'exec', container, 'mkdir', directory], check=True)
        with tempfile.TemporaryDirectory(prefix='pomlet-response-encoding-') as scratch:
            staging = Path(scratch)
            shutil.copy2(Path(__file__).with_name('response-server.pl'), staging / 'server.pl')
            for name, (encoding, body) in responses().items():
                headers = ['HTTP/1.1 200 OK', f'Content-Length: {len(body)}',
                           'Cache-Control: no-store', 'Connection: close']
                if encoding:
                    headers.append('Content-Encoding: ' + encoding)
                (staging / (name + '.headers')).write_bytes(('\r\n'.join(headers) + '\r\n\r\n').encode())
                (staging / (name + '.body')).write_bytes(body)
            subprocess.run(['podman', 'cp', str(staging) + '/.', container + ':' + directory], check=True)
        server = subprocess.Popen(['podman', 'exec', container, 'perl', directory + '/server.pl', directory],
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        handshake = server.stdout.readline().split()
        if len(handshake) != 2:
            raise RuntimeError('Fixture server failed: ' + server.stderr.read()[:300])
        server_pid, port = map(int, handshake)
        return subprocess.run([sys.executable, str(repo / 'tools/run-appkit-test'),
                               '--config', str(profile), 'ResponseEncoding',
                               '127.0.0.1', str(port)], cwd=repo).returncode
    finally:
        if server_pid and server.poll() is None:
            subprocess.run(['podman', 'exec', container, 'perl', '-e', 'kill "TERM", shift', str(server_pid)], check=True)
        if server:
            server.communicate(timeout=5)
        subprocess.run(['podman', 'exec', container, 'rm', '-rf', directory], check=True)


if __name__ == '__main__':
    sys.exit(main())
