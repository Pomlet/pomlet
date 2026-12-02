#!/usr/bin/env python3
"""Replace the host clipboard with synthetic text and test a private X bridge.

This explicitly invoked integration fixture never reads the previous clipboard.
It neither enters text nor changes focus in any application.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
import subprocess
import time

from clipboard import Endpoint, close, convert, flush, pump


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--private-display', required=True)
    args = parser.parse_args()
    ep = Endpoint(args.private_display)
    owner = paste = None
    try:
        for repeats in [1, 2000]:
            payload = ('Pomlet synthetic host to private — λ\n' * repeats).encode()
            owner = subprocess.Popen(
                ['wl-copy', '--foreground', '--type', 'text/plain;charset=utf-8'],
                stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            # communicate() would wait for the selection owner to exit.
            owner.stdin.write(payload)
            owner.stdin.close()
            pump([ep], .7)
            convert(ep.d, ep.selection, ep.a('UTF8_STRING'), ep.a('POMLET_FIXTURE'), ep.window, 0)
            flush(ep.d)
            assert pump([ep], 5, ep) == payload, 'Host to private synthetic paste failed'

            payload = ('Pomlet synthetic private to host — λ\n' * repeats).encode()
            ep.own(payload)
            pump([ep], .7)
            paste = subprocess.Popen(
                ['wl-paste', '--no-newline', '--type', 'text/plain;charset=utf-8'],
                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            # Drain concurrently while serving the source's X selection requests.
            with ThreadPoolExecutor(max_workers=1) as reader:
                result_future = reader.submit(paste.communicate, timeout=6)
                deadline = time.monotonic() + 5
                while not result_future.done() and time.monotonic() < deadline:
                    pump([ep], .05)
                result = result_future.result(timeout=2)[0]
            assert paste.returncode == 0 and result == payload, 'Private to host synthetic paste failed'
            if owner.poll() is None:
                owner.terminate()
            owner.wait(timeout=2)
        print('PASS: host Wayland ↔ private X11, Unicode and 74 KB, no focus changes')
    finally:
        close(ep.d)
        for process in [paste, owner]:
            if process is not None and process.poll() is None:
                process.terminate()
                process.wait(timeout=2)


if __name__ == '__main__':
    main()
