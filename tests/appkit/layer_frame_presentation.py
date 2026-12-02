#!/usr/bin/env python3
"""Run the owned layer presentation fixture and inspect its private X drawable."""

import argparse
import collections
import ctypes
import ctypes.util
import json
import os
from pathlib import Path
import subprocess
import time


def x_capture(display_name, library, output, window_title="pomlet-frame-presentation-fixture"):
    x = ctypes.CDLL(library)
    pointer = ctypes.c_void_p
    integer = ctypes.c_int
    unsigned = ctypes.c_uint
    window = ctypes.c_ulong
    ref = ctypes.POINTER
    x.XOpenDisplay.argtypes = [ctypes.c_char_p]
    x.XOpenDisplay.restype = pointer
    x.XDefaultRootWindow.argtypes = [pointer]
    x.XDefaultRootWindow.restype = window
    x.XQueryTree.argtypes = [pointer, window, ref(window), ref(window), ref(ref(window)), ref(unsigned)]
    x.XFetchName.argtypes = [pointer, window, ref(ctypes.c_char_p)]
    x.XFree.argtypes = [pointer]
    x.XGetGeometry.argtypes = [pointer, window, ref(window), ref(integer), ref(integer), ref(unsigned), ref(unsigned), ref(unsigned), ref(unsigned)]
    x.XGetImage.argtypes = [pointer, window, integer, integer, unsigned, unsigned, window, integer]
    x.XGetImage.restype = pointer
    x.XGetPixel.argtypes = [pointer, integer, integer]
    x.XGetPixel.restype = window
    x.XDestroyImage.argtypes = [pointer]
    x.XCloseDisplay.argtypes = [pointer]

    @ctypes.CFUNCTYPE(integer, pointer, pointer)
    def ignore_nonviewable(display, event):
        return 0

    x.XSetErrorHandler.argtypes = [pointer]
    x.XSetErrorHandler(ctypes.cast(ignore_nonviewable, pointer))
    display = x.XOpenDisplay(display_name.encode())
    assert display, f"cannot open private display {display_name}"

    def children(wid):
        root, parent, count = window(), window(), unsigned()
        items = ref(window)()
        if not x.XQueryTree(display, wid, ctypes.byref(root), ctypes.byref(parent), ctypes.byref(items), ctypes.byref(count)):
            return []
        result = [items[index] for index in range(count.value)]
        if items:
            x.XFree(items)
        return result

    def tree(wid):
        result = []
        for child in children(wid):
            result.append(child)
            result.extend(tree(child))
        return result

    def title(wid):
        text = ctypes.c_char_p()
        if not x.XFetchName(display, wid, ctypes.byref(text)):
            return ""
        try:
            return text.value.decode() if text.value else ""
        finally:
            if text:
                x.XFree(text)

    try:
        found = next((wid for wid in tree(x.XDefaultRootWindow(display))
                      if title(wid) == window_title), None)
        assert found, "private fixture window not found"
        report = []
        for wid in [found] + tree(found):
            root = window()
            xx, yy = integer(), integer()
            width, height, border, depth = unsigned(), unsigned(), unsigned(), unsigned()
            assert x.XGetGeometry(display, wid, ctypes.byref(root), ctypes.byref(xx), ctypes.byref(yy), ctypes.byref(width), ctypes.byref(height), ctypes.byref(border), ctypes.byref(depth))
            if depth.value == 0:
                continue
            image = x.XGetImage(display, wid, 0, 0, width.value, height.value, window(-1).value, 2)
            if not image:
                continue
            try:
                assert (width.value, height.value) == (32, 16), "unexpected fixture drawable size"
                colors = collections.Counter(x.XGetPixel(image, px, py) & 0xffffff
                                             for py in range(height.value)
                                             for px in range(width.value))
            finally:
                x.XDestroyImage(image)
            report.append({"window": hex(wid), "frame": [xx.value, yy.value, width.value, height.value],
                           "colors": {hex(color): count for color, count in colors.items()}})
        output.write_text(json.dumps(report, indent=2) + "\n")
        # A root layer composes into the window, or into one native child window on top
        assert 1 <= len(report) <= 2, "expected the window and at most one root layer drawable"
        return report[-1]["colors"]
    finally:
        x.XCloseDisplay(display)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prefix", required=True, type=Path, help="host path of the Darling prefix")
    parser.add_argument("--display", required=True, help="private X display used by the fixture command")
    parser.add_argument("--evidence-dir", required=True, type=Path)
    parser.add_argument("--fixture-log", type=Path, help="existing launcher redirects here; otherwise use captured command output")
    parser.add_argument("--x11-library", default=ctypes.util.find_library("X11"))
    parser.add_argument("--expect-stale", action="store_true", help="verify the unchanged baseline failure")
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("provide a fixture command after --")
    if not args.x11_library:
        parser.error("libX11 unavailable; pass --x11-library")

    marker_dir = args.prefix / "private/tmp"
    assert marker_dir.is_dir(), "Darling prefix private/tmp must exist"
    args.evidence_dir.mkdir(parents=True, exist_ok=True)
    markers = {stage: marker_dir / f"pomlet-frame-presentation-{stage}"
               for stage in ["timer", "offscreen", "finish"]}
    for marker in markers.values():
        marker.unlink(missing_ok=True)
    output_log = args.evidence_dir / "fixture-command.log"
    log = args.fixture_log or output_log
    log.unlink(missing_ok=True)
    environment = dict(os.environ, DISPLAY=args.display)

    with output_log.open("w") as output:
        process = subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT, env=environment)

        def wait_for(stage):
            deadline = time.monotonic() + 30
            while time.monotonic() < deadline:
                if log.exists() and stage in log.read_text():
                    return
                assert process.poll() is None, f"fixture exited before {stage}"
                time.sleep(.025)
            raise AssertionError(f"timeout waiting for {stage}")

        try:
            wait_for("FRAME DISPLAY READY")
            initial = x_capture(args.display, args.x11_library, args.evidence_dir / "display.json")
            markers["timer"].touch()
            wait_for("FRAME TIMER READY")
            timer = x_capture(args.display, args.x11_library, args.evidence_dir / "timer.json")
            markers["offscreen"].touch()
            wait_for("FRAME OFFSCREEN READY")
            offscreen = x_capture(args.display, args.x11_library, args.evidence_dir / "offscreen.json")
        finally:
            for marker in markers.values():
                marker.touch()
            status = process.wait(timeout=8)
            if log.exists():
                (args.evidence_dir / "fixture.log").write_text(log.read_text())
            for marker in markers.values():
                marker.unlink(missing_ok=True)

    red_green = {"0xff0000": 256, "0xff00": 256}
    assert initial == red_green, "normal backed display must present both regions"
    expected = red_green if args.expect_stale else {"0xff": 512}
    assert timer == expected, "timer frame presentation mismatch"
    assert offscreen == expected, "offscreen drawing changed visible frame"
    fixture_output = (args.evidence_dir / "fixture.log").read_text()
    if args.expect_stale:
        assert status == 21 and "FRAME TIMER flushes=0" in fixture_output
        print("BASELINE RED: timer leaves stale X pixels and performs no presentation")
    else:
        assert status == 0 and "FRAME TIMER BATCHING PASS" in fixture_output
        print("PASS: normal display, timer frame batching, X pixels and offscreen preservation")


if __name__ == "__main__":
    main()
