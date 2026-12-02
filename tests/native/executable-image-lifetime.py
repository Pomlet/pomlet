"""Observe only fixture-file descriptors in an explicitly disposable prefix."""

import argparse
from pathlib import Path
import re
import subprocess
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prefix", required=True)
    parser.add_argument("--runner", required=True)
    parser.add_argument("--config", required=True)
    parser.add_argument("--log", required=True)
    args = parser.parse_args()
    if not re.fullmatch(r"/tmp/pomlet-owned-cache-[0-9a-f]{12}", args.prefix):
        parser.error("requires an owned disposable prefix")

    container = "pomlet-darling-baseline"

    def remote(*command, check=True):
        return subprocess.run(["podman", "exec", container, *command], check=check,
                              capture_output=True, text=True, timeout=10)

    remote("test", "-f", args.prefix + "/private/var/db/pomlet-owned-cache-marker")
    server = remote("cat", args.prefix + "/.init.pid").stdout.strip()
    if not server.isdecimal():
        raise RuntimeError("invalid owned server PID")
    control = args.prefix + "/private/var/db/pomlet-image-lifetime/"
    with Path(args.log).open("w") as log:
        process = subprocess.Popen(["python3", args.runner, "--config", args.config,
                                    "ExecutableImageLifetime"], stdout=log, stderr=subprocess.STDOUT)
        try:
            def ready(name):
                deadline = time.monotonic() + 45
                while remote("test", "-f", control + name + "-ready", check=False).returncode:
                    if process.poll() is not None or time.monotonic() > deadline:
                        raise RuntimeError("fixture did not reach " + name)
                    time.sleep(0.1)

            def release(name):
                remote("touch", control + name + "-go")

            ready("loaded")
            binary = remote("find", args.prefix + "/private/var/pomlet-owned-cache-fixtures",
                            "-name", "ExecutableImageLifetime-sdk-test", "-type", "f").stdout.splitlines()
            if len(binary) != 1:
                raise RuntimeError("expected exactly one staged fixture")
            identity = remote("stat", "-Lc", "%d:%i", binary[0]).stdout.strip()

            def retained(identity, expected):
                # stat compares device/inode; never read any descriptor payload.
                script = '''count=0
for fd in /proc/"$1"/fd/*; do
    if [ "$(stat -Lc '%d:%i' "$fd" 2>/dev/null)" = "$2" ]; then count=$((count+1)); fi
done
printf '%s\\n' "$count"
'''
                deadline = time.monotonic() + 3
                while True:
                    actual = int(remote("sh", "-c", script, "image-fds", server, identity).stdout)
                    if actual == expected:
                        print(f"EXECUTABLE IMAGE retained={actual} expected={expected}", flush=True)
                        return
                    if time.monotonic() > deadline:
                        raise AssertionError(f"retained={actual} expected={expected}")
                    time.sleep(0.1)

            retained(identity, 1)
            # Replace only this test executable. A pathname lookup now sees a
            # different inode, while the running image must retain the original.
            remote("cp", "--", binary[0], binary[0] + ".replacement")
            remote("mv", "--", binary[0] + ".replacement", binary[0])
            replacement = remote("stat", "-Lc", "%d:%i", binary[0]).stdout.strip()
            if replacement == identity:
                raise AssertionError("fixture pathname was not replaced")
            retained(identity, 1)
            retained(replacement, 0)
            release("loaded")
            ready("forked")
            retained(identity, 1)
            retained(replacement, 0)
            release("forked")
            ready("executed")
            retained(identity, 1)
            retained(replacement, 1)
            release("child")
            release("executed")
            ready("child-exited")
            retained(identity, 0)
            retained(replacement, 1)
            release("child-exited")
            if process.wait(timeout=15):
                raise RuntimeError("fixture failed; see " + args.log)
            retained(identity, 0)
            retained(replacement, 0)
        finally:
            # Release only this fixture's gates, including on an expected RED run.
            for name in ("loaded", "forked", "child", "executed", "child-exited"):
                remote("touch", control + name + "-go", check=False)
            try:
                process.wait(timeout=15)
            except subprocess.TimeoutExpired:
                process.terminate()
                process.wait(timeout=5)


if __name__ == "__main__":
    main()
