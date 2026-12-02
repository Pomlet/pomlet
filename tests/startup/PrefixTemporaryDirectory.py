#!/usr/bin/env python3
"""Exercise the actual launcher helper only inside disposable owned directories."""
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile

probe = str(Path(sys.argv[1]).resolve())


def run(prefix, uid=None):
    args = [probe, str(prefix)]
    if uid is not None:
        args.append(str(uid))
    return subprocess.run(args, capture_output=True, text=True)


with tempfile.TemporaryDirectory(prefix="pomlet-owned-prefix-temp-") as folder:
    base = Path(folder)

    def make_prefix(name):
        prefix = base / name
        (prefix / "private/var").mkdir(parents=True)
        return prefix

    prefix = make_prefix("prepopulated")
    assert run(prefix).returncode == 0
    path = prefix / "private/var/tmp"
    assert stat.S_IMODE(path.stat().st_mode) == 0o1777
    marker = path / "preserved"
    marker.write_text("owned test marker")
    path.chmod(0o755)
    assert run(prefix).returncode == 0
    assert stat.S_IMODE(path.stat().st_mode) == 0o1777
    assert marker.read_text() == "owned test marker"
    print("MISSING + EXISTING MODE1777 + CONTENT PRESERVATION PASS")

    prefix = make_prefix("file")
    (prefix / "private/var/tmp").write_text("owned non-directory")
    assert run(prefix).returncode == 1
    print("NON-DIRECTORY REJECTION PASS")

    prefix = make_prefix("symlink")
    target = base / "owned-target"
    target.mkdir(mode=0o700)
    (prefix / "private/var/tmp").symlink_to(target)
    assert run(prefix).returncode == 1
    assert stat.S_IMODE(target.stat().st_mode) == 0o700
    print("SYMLINK REJECTION + TARGET MODE PRESERVATION PASS")


if os.geteuid() == 0:
    with tempfile.TemporaryDirectory(prefix="pomlet-owned-unprivileged-prefix-") as folder:
        prefix = Path(folder)
        prefix.chmod(0o700)
        (prefix / "private/var").mkdir(parents=True)
        for path in [prefix, prefix / "private", prefix / "private/var"]:
            os.chown(path, 65534, 65534)

        result = run(prefix, 65534)
        assert result.returncode == 0, result.stderr
        target = prefix / "private/var/tmp"
        info = target.stat()
        assert info.st_uid == 65534 and info.st_gid == 65534
        assert stat.S_IMODE(info.st_mode) == 0o1777
        print("UNPRIVILEGED CREATION + UID/GID RESTORATION PASS")

        target.rmdir()
        protected = prefix / "owned-root-parent"
        protected.mkdir(mode=0o700)
        (prefix / "private/var").rmdir()
        (prefix / "private/var").symlink_to(protected)
        assert run(prefix, 65534).returncode == 1
        assert not (protected / "tmp").exists()
        print("ROOT-ONLY PARENT SYMLINK CANNOT BE MODIFIED PASS")

    with tempfile.TemporaryDirectory(prefix="pomlet-owned-root-temp-") as folder:
        prefix = Path(folder)
        prefix.chmod(0o700)
        (prefix / "private/var").mkdir(parents=True)
        for path in [prefix, prefix / "private", prefix / "private/var"]:
            os.chown(path, 65534, 65534)

        target = prefix / "private/var/tmp"
        target.mkdir()
        target.chmod(0o1777)
        result = run(prefix, 65534)
        assert result.returncode == 0, result.stderr
        assert target.stat().st_uid == 0
        assert stat.S_IMODE(target.stat().st_mode) == 0o1777
        print("ROOT-OWNED1777 ACCEPTED AS65534 + OWNER PRESERVED PASS")

        target.chmod(0o755)
        assert run(prefix, 65534).returncode == 1
        assert target.stat().st_uid == 0
        assert stat.S_IMODE(target.stat().st_mode) == 0o755
        print("WRONG MODE UNOWNED DIRECTORY FAILS WITHOUT MUTATION PASS")
else:
    print("UID/GID controls require root in an isolated user namespace")
