#!/usr/bin/env python3
"""Exercise a disposable shellspawn instance through its Unix socket."""

import array
from pathlib import Path
import socket
import struct
import sys
import tempfile
import time


def check(socket_path, mode):
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
        client.settimeout(3)
        client.connect(str(socket_path))

        if mode == "truncated-header":
            client.sendall(struct.pack("<HH", 7, 9)[:1])
            client.shutdown(socket.SHUT_WR)
            assert client.recv(1) == b"", "Truncated command was not rejected"
            return

        def send(kind, payload=b"", descriptors=None):
            header = struct.pack("<HH", kind, len(payload))
            ancillary = [] if descriptors is None else [
                (socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", descriptors))
            ]

            if (mode == "header" and kind == 7) or (mode == "go-header" and kind == 4):
                assert client.sendmsg([header[:1]], ancillary) == 1
                time.sleep(0.03)
                client.sendall(header[1:] + payload)
            elif mode == "payload" and kind == 7:
                client.sendall(header + payload[:1])
                time.sleep(0.03)
                client.sendall(payload[1:])
            elif ancillary:
                record = header + payload
                sent = client.sendmsg([record], ancillary)
                assert sent > 0
                client.sendall(record[sent:])
            else:
                client.sendall(header + payload)

        length = 16000 if mode == "long-argument" else 16
        send(7, b"/bin/bash")
        arguments = [
            b"/bin/bash", b"-c",
            b'test "${#1}" -eq "$2" || exit 9; printf SHELLSPAWN_OK; exit 7',
            b"test", b"x" * length, str(length).encode(),
        ]
        for argument in arguments:
            send(1, argument)

        with tempfile.TemporaryFile() as output, open("/dev/null", "rb") as stdin:
            send(4, descriptors=[stdin.fileno(), output.fileno(), output.fileno()])
            response = b""
            while len(response) < 4:
                part = client.recv(4 - len(response))
                if not part:
                    break
                response += part

            assert len(response) == 4, "No child exit status"
            assert struct.unpack("<i", response)[0] == 7, "Wrong child exit status"
            output.seek(0)
            assert output.read() == b"SHELLSPAWN_OK", "Wrong child output"


if __name__ == "__main__":
    socket_path = Path(sys.argv[1])
    failed = False
    for mode in ["complete", "header", "payload", "go-header", "long-argument", "truncated-header", "complete"]:
        try:
            check(socket_path, mode)
            print(mode, "PASS", flush=True)
        except (OSError, AssertionError) as error:
            print(mode, "FAIL", type(error).__name__, str(error), flush=True)
            failed = True

    sys.exit(1 if failed else 0)
