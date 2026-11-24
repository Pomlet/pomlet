"""Create/unlock an Oriel-owned default keychain without exposing its secret."""

import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import resource
import runpy
import stat
import subprocess


_HELPER = '/usr/local/libexec/oriel-word-keychain'
_NO_DEFAULT = -25307


def _command(container, environment, prefix, action, bootstrap_uid=None):
    if bootstrap_uid is not None and (type(bootstrap_uid) is not int or bootstrap_uid != 0):
        raise RuntimeError('User bootstrap supports only the current root-owned Darling prefix')
    context = [] if bootstrap_uid is None else ['/bin/launchctl', 'asuser', str(bootstrap_uid)]
    return ['podman', 'exec', '-i', '-e', 'DPREFIX=' + prefix,
                  '-e', 'DARLING_NOOVERLAYFS=1', container, 'darling', 'shell',
                  *context,
                  '/usr/bin/env', *(f'{key}={value}' for key, value in environment.items()),
                  _HELPER, action]


def _invoke(container, environment, prefix, action, secret=None, bootstrap_uid=None):
    try:
        result = subprocess.run(_command(container, environment, prefix, action, bootstrap_uid), stdin=secret or subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=20)
    except subprocess.TimeoutExpired:
        raise RuntimeError('Keychain preflight timed out') from None
    try:
        metadata = json.loads(result.stdout)
        if not isinstance(metadata, dict) or not isinstance(metadata.get('status'), int):
            raise ValueError
    except (ValueError, UnicodeError):
        raise RuntimeError('Keychain helper is missing or did not return valid status metadata') from None
    return metadata


def _secret_path(container, prefix, state):
    identity = hashlib.sha256((container + '\0' + prefix).encode()).hexdigest()[:20]
    return Path(state) / 'keychain' / (identity + '.unlock')


def _open_secret(secret_path):
    fd = os.open(secret_path, os.O_RDONLY | os.O_NOFOLLOW)
    source = os.fdopen(fd, 'rb')
    metadata = os.fstat(source.fileno())
    if (not stat.S_ISREG(metadata.st_mode) or metadata.st_uid != os.getuid()
            or stat.S_IMODE(metadata.st_mode) != 0o600 or metadata.st_size != 64):
        source.close()
        raise RuntimeError('Managed keychain unlock file has invalid ownership or permissions')
    return source


def _secret_action(container, environment, prefix, action, secret_path, bootstrap_uid=None):
    with _open_secret(secret_path) as source:
        # Direct file-descriptor passthrough: no secret reads, argv or logging.
        result = _invoke(container, environment, prefix, action, source, bootstrap_uid)
    if result['status'] or not result.get('managed') or not result.get('default_available'):
        raise RuntimeError(f"Keychain {action} failed (status {result['status']})")
    return result


def ensure_keychain(container, environment, state, prefix='/prefix', bootstrap_uid=None):
    """Leave existing defaults alone; manage only a keychain provisioned here."""
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    if any(not re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', key) or not isinstance(value, str)
           for key, value in environment.items()):
        raise RuntimeError('Invalid runtime environment')
    state = Path(state) / 'keychain'
    state.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory = state.stat()
    if state.is_symlink() or directory.st_uid != os.getuid() or stat.S_IMODE(directory.st_mode) != 0o700:
        raise RuntimeError('Managed keychain state directory must be private')
    identity = hashlib.sha256((container + '\0' + prefix).encode()).hexdigest()[:20]
    secret_path = _secret_path(container, prefix, state.parent)
    lock_fd = os.open(state / (identity + '.lock'), os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    with os.fdopen(lock_fd, 'a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        current = _invoke(container, environment, prefix, 'status', bootstrap_uid=bootstrap_uid)
        if current['status'] == 0 and current.get('default_available'):
            if not current.get('managed') or not secret_path.exists():
                return {'created': False, 'managed': False, 'default_available': True}
            created = False
        elif current['status'] == _NO_DEFAULT:
            if current.get('managed_exists') or secret_path.exists():
                raise RuntimeError('Managed keychain state already exists; refusing replacement')
            fd = os.open(secret_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
            with os.fdopen(fd, 'wb') as destination:
                destination.write(os.urandom(32).hex().encode('ascii'))
                destination.flush()
                os.fsync(destination.fileno())
            # Preserve this identity on failure; never rotate an existing unlock file.
            _secret_action(container, environment, prefix, 'create', secret_path, bootstrap_uid)
            created = True
        else:
            raise RuntimeError(f"Cannot query the default keychain (status {current['status']})")
        _secret_action(container, environment, prefix, 'unlock', secret_path, bootstrap_uid)
        return {'created': created, 'managed': True, 'default_available': True}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--config', type=Path)
    args = parser.parse_args()
    api = runpy.run_path(str(Path(__file__).with_name('word-session')))
    session = api['Session'](args.config or api['default_profile']())
    try:
        result = ensure_keychain(session.container, session.runtime['environment'], session.state,
                                 bootstrap_uid=session.user_bootstrap_uid())
        if result['managed']:
            (session.state / 'keychain.enabled').touch(mode=0o600)
    except (OSError, RuntimeError) as error:
        parser.exit(1, 'word-keychain: ' + str(error) + '\n')
    print(json.dumps(result))
