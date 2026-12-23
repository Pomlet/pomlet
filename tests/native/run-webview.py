#!/usr/bin/env python3
"""Own a private desktop and D-Bus session for the native engine fixture."""
import argparse
import os
from pathlib import Path
import re
import resource
import socket
import subprocess
import sys
import tempfile
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('helper')
parser.add_argument('x11_library')
parser.add_argument('xvfb')
parser.add_argument('output_directory')
parser.add_argument('openssl')
parser.add_argument('--weston', type=Path)
parser.add_argument('--xtst-library', type=Path)
parser.add_argument('--test-input', action='store_true')
parser.add_argument('--fixture', choices=['webview.py', 'webview-stores.py', 'webview-passkeys.py', 'webview-stage.py'], default='webview.py')
parser.add_argument('--scene-pixels', type=Path)
options = parser.parse_args()
resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
if options.weston and not options.scene_pixels:
    parser.error('Weston scene verification requires --scene-pixels')
if options.fixture == 'webview-stage.py' and not options.weston:
    parser.error('The stage fixture requires --weston')
if options.test_input and (options.fixture != 'webview.py' or not options.xtst_library):
    parser.error('Input verification requires webview.py and --xtst-library')
fixture = Path(__file__).with_name(options.fixture)
output = Path(options.output_directory).resolve()
output.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix='pomlet-native-webview-') as temporary:
    private = Path(temporary)
    certificate, key = private / 'fixture.pem', private / 'fixture.key'
    subprocess.run([options.openssl, 'req', '-x509', '-newkey', 'rsa:2048', '-nodes',
        '-sha256', '-days', '1', '-subj', '/CN=Native WebKit TLS fixture',
        '-addext', 'subjectAltName=IP:127.0.0.1', '-keyout', str(key), '-out', str(certificate)],
        check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # No service activation: desktop portals must not connect to the host UI.
    config = private / 'bus.conf'
    config.write_text('<busconfig><type>session</type><listen>unix:tmpdir=' + temporary +
        '</listen><policy context="default"><allow own="*"/>'
        '<allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>')
    socket_name = 'pomlet-native-webview-' + str(os.getpid())
    desktop_log = output / 'desktop.log'
    desktop_log.unlink(missing_ok=True)
    if options.weston:
        command = [str(options.weston), '--backend=headless', '--renderer=pixman',
            '--debug', '--width=800', '--height=600', '--socket=' + socket_name,
            '--idle-time=0', '--xwayland', '--no-config', '--log=' + str(desktop_log)]
    else:
        number = next(n for n in range(100, 200)
            if not Path(f'/tmp/.X{n}-lock').exists() and not Path(f'/tmp/.X11-unix/X{n}').exists())
        command = [options.xvfb, f':{number}', '-screen', '0', '800x600x24', '-nolisten', 'tcp']
    with (output / 'desktop-stderr.log').open('w') as log:
        server = subprocess.Popen(command, stdout=log, stderr=log)
        try:
            deadline = time.monotonic() + 10
            while True:
                assert server.poll() is None, 'Private desktop exited'
                if options.weston:
                    text = desktop_log.read_text() if desktop_log.exists() else ''
                    assigned = re.findall(r'xserver listening on display :([0-9]+)', text)
                    number = int(assigned[-1]) if assigned else None
                if number is not None:
                    try:
                        with socket.socket(socket.AF_UNIX) as connection:
                            connection.connect(f'/tmp/.X11-unix/X{number}')
                        break
                    except OSError:
                        pass
                if time.monotonic() >= deadline:
                    raise TimeoutError('Private desktop readiness expired')
                time.sleep(0.05)
            environment = dict(os.environ, DISPLAY=f':{number}', POMLET_NATIVE_TEST_DISPLAY=f':{number}', GDK_BACKEND='x11',
                GSK_RENDERER='cairo', GTK_A11Y='none', GIO_USE_VFS='local', XDG_CURRENT_DESKTOP='pomlet-test')
            for name in ('WAYLAND_DISPLAY', 'WAYLAND_SOCKET', 'XAUTHORITY', 'DBUS_SESSION_BUS_ADDRESS'):
                environment.pop(name, None)
            if options.weston:
                environment.update(WAYLAND_DISPLAY=socket_name,
                    POMLET_WESTON_SCREENSHOOTER=str(options.weston.with_name('weston-screenshooter')),
                    POMLET_SCENE_PIXELS=str(options.scene_pixels))
            subprocess.run(['dbus-run-session', '--config-file=' + str(config), '--',
                sys.executable, str(fixture), str(Path(options.helper).resolve()), options.x11_library,
                str(output), str(certificate), str(key),
                *([str(options.xtst_library)] if options.test_input else [])], env=environment, check=True, timeout=90)
        finally:
            server.terminate()
            server.wait(timeout=5)
