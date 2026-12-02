#!/usr/bin/env python3
"""Exercise owned OAuth redirects through actual Office and the native WK bridge.

Run inside the caller's resource budget. Only a private Xvfb desktop, broker,
ephemeral browser store and loopback HTTP fixture are created; Word is untouched.
The explicit --provider-error mode instead tests Microsoft's public prompt=none
error redirect without account input or an existing browser store.
"""
import argparse
from contextlib import ExitStack
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import runpy
import select
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time


REPO = Path(__file__).resolve().parents[2]


def stop(process):
    # The leader can exit before an owned descendant; terminate its group too.
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        process.wait(timeout=3)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--config', required=True, type=Path)
    parser.add_argument('--gio-modules', type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--lifecycle', action='store_true',
        help='exercise real completion, window close and a modal session')
    mode.add_argument('--transfer', action='store_true',
        help='exercise real hosted-browser transfer and cookie clearing')
    mode.add_argument('--transfer-navigation', action='store_true',
        help='trigger hosted-browser transfer from an in-flight page navigation')
    mode.add_argument('--provider-error', choices=('common', 'consumers'), metavar='REALM',
        help='exercise Microsoft prompt=none redirect in an empty store, without account input')
    parser.add_argument('helper', type=Path)
    parser.add_argument('xvfb', type=Path)
    parser.add_argument('output_directory', type=Path)
    options = parser.parse_args()
    transfer = options.transfer or options.transfer_navigation
    helper = options.helper.resolve(strict=True)
    xvfb = options.xvfb.resolve(strict=True)
    output = options.output_directory.resolve()
    output.mkdir(parents=True, exist_ok=True)
    session = runpy.run_path(str(REPO / 'tools/word-session'))['Session'](options.config)
    prefix = session.prefix()
    profile = session.profile
    runtime = profile['runtime']['environment']
    image = next((str(Path(directory) / 'WebKit.framework/Versions/A/WebKit')
        for directory in runtime.get('DYLD_FRAMEWORK_PATH', '').split(':')
        if directory.startswith('/') and
        (prefix / directory.lstrip('/') / 'WebKit.framework/Versions/A/WebKit').is_file()), None)
    if not image:
        parser.error('configured DYLD_FRAMEWORK_PATH has no WebKit image in the runtime prefix')

    counts = {'authorize': 0, 'post': 0, 'callback': 0, 'unexpected': 0, 'seed': 0, 'handoff': 0}
    cookies, agents, cleared = [], [], []

    class Handler(BaseHTTPRequestHandler):
        def agent(self):
            agents.append(self.headers.get('User-Agent', '').endswith(' PomletOAuthFixture/1.0'))

        def do_GET(self):
            self.agent()
            seed = transfer and self.path in ('/seed', '/seed?transfer=1')
            if seed:
                counts['seed'] += 1
                body = b'Owned cookie seed'
                if options.transfer_navigation:
                    body = b'<script>location.href="/handoff"</script>'
            elif options.transfer_navigation and self.path == '/handoff':
                counts['handoff'] += 1
                body = b'<script>location.href="oneauth:owned-transfer"</script>'
            elif self.path in ('/authorize', '/authorize?fragment=1'):
                counts['authorize'] += 1
                cleared.append('seed=owned-only' not in (self.headers.get('Cookie') or ''))
                action = '/login-fragment' if '?' in self.path else '/login'
                body = ('<!doctype html><form method="post" action="' + action + '">'
                    '<input name="fixture" value="owned-only"></form>'
                    '<script>document.querySelector("form").requestSubmit()</script>').encode()
            else:
                counts['callback' if self.path.startswith('/callback') else 'unexpected'] += 1
                body = b'Owned callback must be intercepted'
            self.send_response(200)
            self.send_header('Content-Type', 'text/html')
            self.send_header('Set-Cookie', ('seed' if seed else 'fixture') + '=owned-only; HttpOnly')
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_POST(self):
            self.agent()
            length = int(self.headers.get('Content-Length', '0'))
            if self.path not in ('/login', '/login-fragment') or length != len(b'fixture=owned-only'):
                counts['unexpected'] += 1
                self.send_error(400)
                return
            if self.rfile.read(length) != b'fixture=owned-only':
                counts['unexpected'] += 1
            counts['post'] += 1
            cookies.append(self.headers.get('Cookie') == 'fixture=owned-only')
            separator = '#' if self.path == '/login-fragment' else '?'
            location = ('http://localhost:%d/callback%s' % (http.server_port, separator) +
                'code=owned%2Bfixture%2Fcode%3D&state=owned-state')
            self.send_response(302)
            self.send_header('Location', location)
            self.send_header('Content-Length', '0')
            self.end_headers()

        def log_message(self, *args):
            pass

    with ExitStack() as stack:
        http = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        stack.callback(http.server_close)
        threading.Thread(target=http.serve_forever, daemon=True).start()
        stack.callback(http.shutdown)
        parent = prefix / 'private/var/pomlet-tests'
        parent.mkdir(parents=True, exist_ok=True)
        private = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix='owned-oauth-', dir=parent)))
        endpoint = '/' + str((private / 'engine.sock').relative_to(prefix))
        number = next(n for n in range(100, 200)
            if not Path(f'/tmp/.X{n}-lock').exists() and not Path(f'/tmp/.X11-unix/X{n}').exists())
        display = f':{number}'
        environment = dict(os.environ, DISPLAY=display, GDK_BACKEND='x11', GSK_RENDERER='cairo',
            GTK_A11Y='none', GIO_USE_VFS='local', XDG_CURRENT_DESKTOP='pomlet-test',
            LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='1',
            DARLING_NATIVE_WEBVIEW_DIAGNOSTIC_FILE=str(output / 'numeric-events.jsonl'))
        for key in ('WAYLAND_DISPLAY', 'WAYLAND_SOCKET', 'XAUTHORITY', 'DBUS_SESSION_BUS_ADDRESS'):
            environment.pop(key, None)
        desktop_log = stack.enter_context((output / 'desktop.log').open('w'))
        desktop = subprocess.Popen([str(xvfb), display, '-screen', '0', '800x600x24',
            '-nolisten', 'tcp'], env=environment, stdout=desktop_log, stderr=desktop_log,
            start_new_session=True)
        stack.callback(stop, desktop)
        deadline = time.monotonic() + 5
        while True:
            if desktop.poll() is not None:
                raise RuntimeError('Private Xvfb exited')
            try:
                # Verify ownership before connecting: another desktop could
                # claim this number between selection and Xvfb startup.
                if int(Path(f'/tmp/.X{number}-lock').read_text().strip()) != desktop.pid:
                    raise OSError('Display belongs to another process')
                with socket.socket(socket.AF_UNIX) as connection:
                    connection.connect(f'/tmp/.X11-unix/X{number}')
                break
            except (OSError, ValueError):
                if time.monotonic() >= deadline:
                    raise TimeoutError('Private Xvfb readiness expired')
                time.sleep(.05)

        # An isolated bus without activation keeps desktop portals off the host UI.
        bus = private / 'bus.conf'
        bus.write_text('<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen>'
            '<policy context="default"><allow own="*"/><allow send_destination="*"/>'
            '<allow receive_sender="*"/></policy></busconfig>')
        command = ['dbus-run-session', '--config-file=' + str(bus), '--', sys.executable,
            str(REPO / 'src/native/webview/broker.py'), '--socket', str(private / 'engine.sock'),
            '--helper', str(helper), '--data-directory', str(private / 'native-storage'), '--diagnostics']
        if options.gio_modules:
            command += ['--gio-modules', str(options.gio_modules.resolve(strict=True))]
        broker_log = stack.enter_context((output / 'broker.log').open('w'))
        broker = subprocess.Popen(command, env=environment, stdout=subprocess.PIPE, stderr=broker_log,
            text=True, start_new_session=True)
        stack.callback(broker.stdout.close)
        stack.callback(stop, broker)
        if not select.select([broker.stdout], [], [], 12)[0] or broker.stdout.readline().strip() != 'NATIVE_WEBVIEW_READY':
            raise RuntimeError('Private broker readiness failed')
        runtime['DISPLAY'] = display
        runtime['DARLING_WEBVIEW_SOCKET'] = endpoint
        runtime.pop('DARLING_WEBVIEW_SELECTOR_LOG', None)
        runtime['DYLD_INSERT_LIBRARIES'] = ':'.join(filter(None, (image, runtime.get('DYLD_INSERT_LIBRARIES'))))
        config = private / 'profile.json'
        config.write_text(json.dumps(profile))
        config.chmod(0o600)
        fixture = 'WebViewOAuthProviderError' if options.provider_error else (
            'OwnedWebViewOAuthTransfer' if transfer else (
                'WebViewOAuthLifecycle' if options.lifecycle else 'WebViewOAuthRedirect'))
        fixture_arguments = [image, options.provider_error] if options.provider_error else [image,
            f'http://127.0.0.1:{http.server_port}/authorize',
            f'http://localhost:{http.server_port}/callback']
        if options.transfer_navigation:
            fixture_arguments.append('owned-navigation-transfer')
        with (output / 'fixture.log').open('w') as log:
            result = subprocess.run([sys.executable, str(REPO / 'tools/run-appkit-test'),
                '--config', str(config), fixture, *fixture_arguments], cwd=REPO,
                stdout=log, stderr=subprocess.STDOUT, timeout=90)
        for line in (output / 'fixture.log').read_text().splitlines():
            if line.startswith(('OAUTH WEBVIEW', 'OAUTH LIFECYCLE', 'OAUTH TRANSFER', 'OAUTH PROVIDER ERROR')):
                print(line, flush=True)
        # This is a shared server: it must remain alive until fixture cleanup.
        native_ok = broker.poll() is None
        if select.select([broker.stdout], [], [], .25)[0]:
            status = broker.stdout.readline().strip().split()
            if len(status) == 2 and status[0] == 'NATIVE_WEBVIEW_EXIT':
                print('OWNED OAUTH nativeExit=%d' % int(status[1]), flush=True)
                native_ok = False
        print('OWNED OAUTH fixtureExit=%d' % result.returncode, flush=True)
        if options.provider_error:
            return result.returncode or (0 if native_ok else 1)
        flows = 1 if transfer else (3 if options.lifecycle else 4)
        passed = result.returncode == 0 and native_ok and counts == {
            'authorize': flows, 'post': flows, 'callback': 0, 'unexpected': 0,
            'seed': int(transfer), 'handoff': int(options.transfer_navigation)} and len(cookies) == flows and all(cookies)
        if transfer:
            passed &= len(cleared) == 1 and all(cleared)
        else:
            passed &= len(agents) == flows * 2 and all(agents)
        print('OWNED OAUTH flows=%d callbackFetches=%d cookies=%d userAgentChecked=%d userAgent=%d passed=%d' %
            (counts['post'], counts['callback'], bool(cookies) and all(cookies),
             not transfer, bool(agents) and all(agents), passed), flush=True)
        return 0 if passed else 1


if __name__ == '__main__':
    sys.exit(main())
