#!/usr/bin/env python3
"""Pass private Cocoa connections to sandboxed native WebKit helpers.

The caller owns the private display and aggregate runtime cgroup. Start this
process in that cgroup so every child inherits the same resource budget.
No transport bytes, URIs, page contents or authentication errors are logged.
"""
import argparse
import fcntl
import os
from pathlib import Path
import resource
import select
import signal
import socket
import stat
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--socket', required=True, type=Path)
    parser.add_argument('--helper', required=True, type=Path)
    parser.add_argument('--data-directory', required=True, type=Path)
    parser.add_argument('--diagnostics', action='store_true', help='report connection and numeric child-exit counts only')
    parser.add_argument('--gio-modules', type=Path,
        help='GLib runtime module directory, when not installed in its default search path')
    parser.add_argument('--credential-bus-address',
        help='Desktop D-Bus address for the Credential portal when using a private session bus')
    options = parser.parse_args()
    endpoint = options.socket.absolute()
    helper = options.helper.resolve(strict=True)
    helper_environment = dict(os.environ)
    if options.credential_bus_address:
        helper_environment['ORIEL_WEBVIEW_CREDENTIAL_BUS_ADDRESS'] = options.credential_bus_address
    if options.gio_modules:
        modules = options.gio_modules.resolve(strict=True)
        if not modules.is_dir():
            parser.error('GLib module path must be a directory')
        helper_environment['GIO_EXTRA_MODULES'] = str(modules)
    check = subprocess.run([str(helper), '--check-runtime'], env=helper_environment,
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if check.returncode:
        parser.error('native helper requires a working GLib TLS provider')
    parent = endpoint.parent.stat()
    if parent.st_uid != os.getuid() or stat.S_IMODE(parent.st_mode) & 0o077:
        parser.error('socket directory must be private and owned by this user')
    if endpoint.exists() or endpoint.is_symlink():
        parser.error('socket path already exists')
    # Bind relative to the directory: the prefix's host path can exceed the
    # sockaddr_un pathname limit even though Darling's virtual path is short.
    os.chdir(endpoint.parent)
    os.umask(0o077)
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    data = options.data_directory.absolute()
    data.mkdir(mode=0o700, exist_ok=True)
    metadata = data.lstat()
    if not stat.S_ISDIR(metadata.st_mode) or metadata.st_uid != os.getuid() or stat.S_IMODE(metadata.st_mode) & 0o077:
        parser.error('data directory must be private and owned by this user')
    lock = os.open(data / 'host.lock', os.O_CREAT | os.O_RDWR | os.O_CLOEXEC | os.O_NOFOLLOW, 0o600)
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        os.close(lock)
        parser.error('data directory already has a native host')
    stopping = False

    def stop(signum, frame):
        nonlocal stopping
        stopping = True

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    child = None
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as listener:
        listener.bind(endpoint.name)
        inode = endpoint.stat().st_ino
        listener.listen(16)
        try:
            # High CLOEXEC duplicates avoid collisions with Popen's own pipes.
            listener_fd = fcntl.fcntl(listener.fileno(), fcntl.F_DUPFD_CLOEXEC, 10)
            lock_fd = fcntl.fcntl(lock, fcntl.F_DUPFD_CLOEXEC, 10)
            try:
                def prepare():
                    os.dup2(listener_fd, 3, inheritable=True)
                    os.dup2(lock_fd, 4, inheritable=True)

                child = subprocess.Popen([str(helper), '--serve', str(data)],
                    preexec_fn=prepare, env=helper_environment, close_fds=False,
                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL)
            finally:
                os.close(listener_fd)
                os.close(lock_fd)
            if not select.select([child.stdout], [], [], 10)[0] or child.stdout.readline() != b'NATIVE_WEBVIEW_ENGINE_READY\n':
                raise RuntimeError('Native host failed readiness')
            child.stdout.close()
            print('NATIVE_WEBVIEW_READY', flush=True)
            while not stopping:
                try:
                    code = child.wait(timeout=0.2)
                    if options.diagnostics:
                        print('NATIVE_WEBVIEW_EXIT', code, flush=True)
                    if code:
                        raise RuntimeError('Native host exited unsuccessfully')
                    break
                except subprocess.TimeoutExpired:
                    pass
        finally:
            if child is not None and child.poll() is None:
                child.terminate()
                try:
                    child.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait()
            if endpoint.exists() and endpoint.stat().st_ino == inode:
                endpoint.unlink()
            os.close(lock)


if __name__ == '__main__':
    main()
