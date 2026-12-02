#!/usr/bin/env python3
"""Inspect old front pixels while the owned X11 child fixture withholds repaint."""

import argparse
import ctypes as c
import ctypes.util
import json
import os
from pathlib import Path
import re
import subprocess
import time


class WindowAttributes(c.Structure):
    _fields_ = [
        ("x", c.c_int), ("y", c.c_int), ("width", c.c_int), ("height", c.c_int),
        ("border_width", c.c_int), ("depth", c.c_int), ("visual", c.c_void_p),
        ("root", c.c_ulong), ("window_class", c.c_int), ("bit_gravity", c.c_int),
        ("win_gravity", c.c_int), ("backing_store", c.c_int), ("backing_planes", c.c_ulong),
        ("backing_pixel", c.c_ulong), ("save_under", c.c_int), ("colormap", c.c_ulong),
        ("map_installed", c.c_int), ("map_state", c.c_int), ("all_event_masks", c.c_long),
        ("your_event_mask", c.c_long), ("do_not_propagate_mask", c.c_long),
        ("override_redirect", c.c_int), ("screen", c.c_void_p),
    ]


class XCapture:
    def __init__(self, display_name, x11_library, composite_library):
        self.x = c.CDLL(x11_library)
        self.composite = c.CDLL(composite_library)
        pointer, window, integer, unsigned, ref = c.c_void_p, c.c_ulong, c.c_int, c.c_uint, c.POINTER
        declarations = {
            "XOpenDisplay": ([c.c_char_p], pointer),
            "XDefaultRootWindow": ([pointer], window),
            "XQueryTree": ([pointer, window, ref(window), ref(window), ref(ref(window)), ref(unsigned)], integer),
            "XFetchName": ([pointer, window, ref(c.c_char_p)], integer),
            "XFree": ([pointer], integer),
            "XGetWindowAttributes": ([pointer, window, ref(WindowAttributes)], integer),
            "XGetImage": ([pointer, window, integer, integer, unsigned, unsigned, window, integer], pointer),
            "XGetPixel": ([pointer, integer, integer], window),
            "XDestroyImage": ([pointer], integer),
            "XFreePixmap": ([pointer, window], integer),
            "XCloseDisplay": ([pointer], integer),
        }
        for name, (arguments, result) in declarations.items():
            function = getattr(self.x, name)
            function.argtypes, function.restype = arguments, result
        self.composite.XCompositeNameWindowPixmap.argtypes = [pointer, window]
        self.composite.XCompositeNameWindowPixmap.restype = window
        self.display = self.x.XOpenDisplay(display_name.encode())
        assert self.display, f"cannot open X display {display_name}"

    def attributes(self, window):
        value = WindowAttributes()
        assert self.x.XGetWindowAttributes(self.display, window, c.byref(value))
        return value

    def find_parent(self):
        def walk(window):
            root, parent, count = c.c_ulong(), c.c_ulong(), c.c_uint()
            items = c.POINTER(c.c_ulong)()
            if not self.x.XQueryTree(self.display, window, c.byref(root), c.byref(parent), c.byref(items), c.byref(count)):
                return
            children = [items[index] for index in range(count.value)]
            if items:
                self.x.XFree(items)
            for child in children:
                yield child
                yield from walk(child)

        found = []
        for window in walk(self.x.XDefaultRootWindow(self.display)):
            title = c.c_char_p()
            if self.x.XFetchName(self.display, window, c.byref(title)) and title.value:
                try:
                    if title.value == b"PomletChildRetentionOracle":
                        found.append(window)
                finally:
                    self.x.XFree(title)
        assert len(found) == 1, f"expected one owned fixture window, found {found}"
        return found[0]

    def capture(self, parent, child, points):
        before = self.attributes(child)
        parent_attributes = self.attributes(parent)
        assert before.map_state == 2 and parent_attributes.map_state == 2
        pixmap = self.composite.XCompositeNameWindowPixmap(self.display, parent)
        assert pixmap
        pixels = {}
        try:
            for row in sorted({y for _, y in points}):
                image = self.x.XGetImage(self.display, pixmap, 0, before.y + row,
                                        parent_attributes.width, 1, 0xffffffff, 2)
                assert image
                try:
                    for column, y in points:
                        if y == row:
                            pixels[f"{column},{row}"] = f"{self.x.XGetPixel(image, before.x + column, 0) & 0xffffff:06x}"
                finally:
                    self.x.XDestroyImage(image)
        finally:
            self.x.XFreePixmap(self.display, pixmap)
        after = self.attributes(child)
        geometry = lambda value: [value.x, value.y, value.width, value.height]
        assert geometry(before) == geometry(after), "child geometry changed during capture"
        return {"time": time.monotonic(), "geometry": geometry(after),
                "bit_gravity": after.bit_gravity, "pixels": pixels}

    def close(self):
        self.x.XCloseDisplay(self.display)


def finish_fixture(process, send, capture, report, evidence_dir, read_log):
    try:
        send("quit")
        report["exit_status"] = process.wait(timeout=8)
    except subprocess.TimeoutExpired:
        report["shutdown_timeout"] = True
        raise
    finally:
        try:
            capture.close()
        finally:
            report["launcher_still_running"] = process.poll() is None
            (evidence_dir / "results.json").write_text(json.dumps(report, indent=2) + "\n")
            (evidence_dir / "fixture.log").write_text(read_log())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--commands", required=True, type=Path, help="host path of fixture's private command file")
    parser.add_argument("--fixture-log", required=True, type=Path, help="host path where launcher redirects fixture stderr")
    parser.add_argument("--evidence-dir", required=True, type=Path)
    parser.add_argument("--display", default=os.environ.get("DISPLAY"))
    parser.add_argument("--x11-library", default=ctypes.util.find_library("X11"))
    parser.add_argument("--composite-library", default=ctypes.util.find_library("Xcomposite"))
    parser.add_argument("--expect-discard", action="store_true", help="verify old ForgetGravity behavior")
    parser.add_argument("command", nargs=argparse.REMAINDER, help="existing fixture launcher after --")
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command or not args.display or not args.x11_library or not args.composite_library:
        parser.error("provide display, X11/XComposite libraries and fixture launcher")
    args.evidence_dir.mkdir(parents=True, exist_ok=True)
    args.commands.write_text("")
    args.fixture_log.write_text("")
    capture = XCapture(args.display, args.x11_library, args.composite_library)
    report = {"captures": []}

    def send(text):
        with args.commands.open("a") as stream:
            stream.write(text + "\n")

    def log():
        return args.fixture_log.read_text(errors="replace")

    with (args.evidence_dir / "launcher.log").open("w") as output:
        process = subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT,
                                   env=dict(os.environ, DISPLAY=args.display))

        def wait_for(predicate):
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                if predicate():
                    return
                assert process.poll() is None, "fixture terminated before protocol completed"
                time.sleep(.02)
            raise AssertionError("fixture protocol timeout")

        def snapshot(phase, points):
            shot = capture.capture(parent, child, points)
            report["captures"].append({"phase": phase, **shot})
            return shot

        try:
            wait_for(lambda: "CHILD ready " in log())
            parent = capture.find_parent()
            send("create")
            wait_for(lambda: "CHILD painted size=240x180 flush=0" in log())
            child = int(re.search(r"CHILD created xid=(0x[0-9a-f]+)", log()).group(1), 16)
            report.update(parent_xid=hex(parent), child_xid=hex(child))
            time.sleep(.1)
            grow_points = [(x, y) for x in [10, 50, 90, 130, 170, 210, 230] for y in [10, 50, 90, 130, 170]]
            initial = snapshot("initial", grow_points)
            assert set(initial["pixels"].values()) == {"ff0000", "00ff00", "0000ff"}
            send("grow")
            wait_for(lambda: "CHILD resized size=400x240 pending-paint=1" in log())
            wait_for(lambda: capture.attributes(child).width == 400)
            for _ in range(3):
                snapshot("grown-pending", grow_points)
                time.sleep(.1)
            send("paint")
            wait_for(lambda: "CHILD painted size=400x240 flush=0" in log())
            time.sleep(.1)
            shrink_points = [(x, y) for x in [10, 50, 90, 130, 170] for y in [10, 50, 90, 110]]
            grown = snapshot("grown-painted", shrink_points)
            assert set(grown["pixels"].values()) == {"ff0000", "00ff00"}
            send("shrink")
            wait_for(lambda: "CHILD resized size=180x120 pending-paint=1" in log())
            wait_for(lambda: capture.attributes(child).width == 180)
            for _ in range(3):
                snapshot("shrunk-pending", shrink_points)
                time.sleep(.1)
            report["grow_preserved"] = all(s["pixels"] == initial["pixels"] for s in report["captures"] if s["phase"] == "grown-pending")
            report["shrink_preserved"] = all(s["pixels"] == grown["pixels"] for s in report["captures"] if s["phase"] == "shrunk-pending")
        finally:
            finish_fixture(process, send, capture, report, args.evidence_dir, log)

    assert report["exit_status"] == 0
    expected_gravity = 0 if args.expect_discard else 1
    assert all(s["bit_gravity"] == expected_gravity for s in report["captures"])
    assert report["grow_preserved"] == (not args.expect_discard)
    assert report["shrink_preserved"] == (not args.expect_discard)
    if args.expect_discard:
        assert all(set(s["pixels"].values()) == {"000000"} for s in report["captures"] if s["phase"].endswith("pending"))
    print("BASELINE RED: child resize discards old front pixels" if args.expect_discard else
          "PASS: backend GL child preserves old front pixels through grow and shrink")


if __name__ == "__main__":
    main()
