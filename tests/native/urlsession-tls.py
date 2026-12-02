#!/usr/bin/env python3
"""Check Office's TLS configuration against disposable local protocol endpoints.

The server runs in the existing Darling container's network namespace. Its fresh
self-signed certificate must remain untrusted; no trust store is modified.
"""
import argparse
from contextlib import contextmanager
import json
from pathlib import Path
import select
import shutil
import subprocess
import sys
import tempfile

REPO = Path(__file__).resolve().parents[2]


@contextmanager
def endpoint(container, directory, version, redirect):
    server = subprocess.Popen(['podman', 'exec', '-i', container, '/usr/bin/perl',
        directory + '/server.pl', directory + '/certificate.pem', directory + '/key.pem',
        version, str(int(redirect))], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL, text=True)
    try:
        if not select.select([server.stdout], [], [], 8)[0]:
            raise TimeoutError('Owned TLS listener readiness expired')
        ready = json.loads(server.stdout.readline())
        if ready.get('ready') != 1:
            raise RuntimeError('Owned TLS listener did not start')
        port = ready['http_port'] if redirect else ready['tls_port']
        yield f'{"http" if redirect else "https"}://127.0.0.1:{int(port)}/owned'
    finally:
        if server.poll() is None:
            server.communicate('stop\n', timeout=8)
        else:
            server.communicate()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--config', required=True, type=Path)
    parser.add_argument('--public-discovery', action='store_true',
        help='also fetch fixed public Microsoft metadata without account input')
    parser.add_argument('output', type=Path)
    options = parser.parse_args()
    profile = json.loads(options.config.read_text())
    container = profile['runtime']['container']
    limits = subprocess.check_output(['podman', 'inspect', '--format',
        '{{.HostConfig.NanoCpus}} {{.HostConfig.CpuQuota}} {{.HostConfig.CpuPeriod}} {{.HostConfig.Memory}}',
        container], text=True).split()
    nano, quota, period, memory = map(int, limits)
    cores = nano / 10**9 if nano > 0 else (quota / period if quota > 0 and period > 0 else 0)
    if not 0 < cores <= 1 or not 0 < memory <= 4 * 2**30:
        parser.error('The existing runtime must be limited to at most 1 CPU / 4 GiB')
    mounted = subprocess.check_output(['podman', 'inspect', '--format',
        '{{range .Mounts}}{{if eq .Destination "/prefix"}}{{.Source}}{{end}}{{end}}',
        container], text=True).strip()
    if not mounted or not Path(mounted).is_absolute():
        parser.error('The runtime must have a /prefix mount')
    prefix = Path(mounted).resolve(strict=True)
    output = options.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    command = [sys.executable, str(REPO / 'tools/run-appkit-test'), '--config',
        str(options.config.resolve()), 'URLSessionTLSVersions']
    results = []

    def check(name, arguments):
        with (output / (name + '.log')).open('w') as log:
            result = subprocess.run(command + arguments, cwd=REPO, stdout=log,
                stderr=subprocess.STDOUT, timeout=35)
        entry = {'case': name, 'exit': result.returncode}
        results.append(entry)
        print(json.dumps(entry), flush=True)

    parent = prefix / 'private/var/pomlet-tests'
    parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='owned-tls-', dir=parent) as temporary:
        private = Path(temporary)
        private.chmod(0o700)
        directory = '/prefix/' + str(private.relative_to(prefix))
        # Generate server material directly into the private fixture directory.
        # No existing credential is read and no generated value is logged.
        subprocess.run(['podman', 'exec', container, '/usr/bin/openssl', 'req',
            '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '1', '-subj',
            '/CN=localhost', '-addext', 'subjectAltName=IP:127.0.0.1',
            '-keyout', directory + '/key.pem', '-out', directory + '/certificate.pem'],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL, check=True, timeout=15)
        for name in ('key.pem', 'certificate.pem'):
            (private / name).chmod(0o600)
        shutil.copyfile(Path(__file__).with_name('urlsession-tls-server.pl'), private / 'server.pl')
        # Different failures distinguish protocol rejection from a compatible
        # handshake that reaches certificate verification. POSIX 54 is the
        # current backend's reset when a configured range cannot be installed.
        cases = [
            ('minimum12', 'tls1_1', None, False, -9801),
            ('certificate12', 'tls1_2', None, False, -9807),
            ('maximum11', 'tls1_2', 'owned-max11', False, -9836),
            ('minimum13', 'tls1_2', 'owned-min13', False, 54),
            ('invalid-range', 'tls1_2', 'owned-invalid-range', False, 54),
            ('redirect-minimum12', 'tls1_1', None, True, -9801),
            ('redirect-maximum11', 'tls1_2', 'owned-max11', True, -9836),
            ('compatible11', 'tls1_1', 'owned-max11', False, -9807),
        ]
        for name, version, mode, redirect, error in cases:
            with endpoint(container, directory, version, redirect) as url:
                check(name, [url, str(error)] + ([mode] if mode else []))
    if options.public_discovery:
        check('public-discovery', ['public-discovery'])
    (output / 'results.json').write_text(json.dumps(results, indent=2) + '\n')
    return int(any(result['exit'] for result in results))


if __name__ == '__main__':
    raise SystemExit(main())
