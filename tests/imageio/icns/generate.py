from pathlib import Path
import struct
import sys
import zlib


def big_endian(value):
    return struct.pack(">I", value)


def png(size):
    def chunk(kind, payload):
        return (big_endian(len(payload)) + kind + payload +
                big_endian(zlib.crc32(kind + payload)))

    row = b"".join(
        bytes((255, 0, 0, 255)) if x < size // 2 else bytes((0, 0, 0, 0))
        for x in range(size)
    )
    header = big_endian(size) * 2 + bytes((8, 6, 0, 0, 0))

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) +
            chunk(b"IDAT", zlib.compress((b"\0" + row) * size)) +
            chunk(b"IEND", b""))


def icns(chunks):
    body = b"".join(
        kind.encode() + big_endian(len(payload) + 8) + payload
        for kind, payload in chunks
    )
    return b"icns" + big_endian(len(body) + 8) + body


directory = Path(sys.argv[1])
directory.mkdir(parents=True, exist_ok=True)
kinds = [
    ("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128),
    ("ic08", 256), ("ic09", 512), ("ic10", 1024), ("ic11", 32),
    ("ic12", 64), ("ic13", 256), ("ic14", 512)
]

for kind, size in kinds:
    (directory / (kind + ".icns")).write_bytes(icns([(kind, png(size))]))

(directory / "combined.icns").write_bytes(icns([
    (kind, png(size)) for kind, size in kinds
]))
(directory / "legacy.icns").write_bytes(icns([
    ("is32", bytes((255, 0, 0)) * 256), ("s8mk", bytes([255]) * 256)
]))

malformed = [
    ("short", b"icns"),
    ("bad-container", b"icns" + big_endian(100)),
    ("short-chunk", icns([("junk", b"")])[:-2]),
    ("underflow", b"icns" + big_endian(16) + b"junk" + big_endian(0)),
    ("unknown", icns([("junk", png(16))])),
    ("truncated-png", icns([("icp4", png(16)[:-5])])),
    ("argb", icns([("ic04", b"ARGB" + bytes(128))])),
    ("truncated-rle", icns([("is32", b"\xff")])),
    ("rle-header-only", icns([("it32", bytes(4))])),
    ("rle-red-only", icns([("is32", bytes((255, 255, 251, 255)))])),
    ("rle-red-green-only", icns([("is32", bytes((255, 255, 251, 255)) * 2)]))
]

for name, data in malformed:
    (directory / (name + ".icns")).write_bytes(data)
