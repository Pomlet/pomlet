#!/usr/bin/env python3
"""Verify timer transfer and actual X progress for the owned animated-view fixture."""

import argparse
import ctypes.util
import os
from pathlib import Path
import subprocess
import time

from layer_frame_presentation import x_capture


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prefix", required=True, type=Path)
    parser.add_argument("--display", required=True)
    parser.add_argument("--evidence-dir", required=True, type=Path)
    parser.add_argument("--fixture-log", type=Path)
    parser.add_argument("--x11-library", default=ctypes.util.find_library("X11"))
    parser.add_argument("--expect-stale", action="store_true")
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command or not args.x11_library:
        parser.error("provide a fixture command and an available libX11")

    marker_dir = args.prefix / "private/tmp"
    assert marker_dir.is_dir()
    markers = [marker_dir / f"pomlet-animation-adoption-{stage}" for stage in ["progress", "finish"]]
    for marker in markers:
        marker.unlink(missing_ok=True)
    args.evidence_dir.mkdir(parents=True, exist_ok=True)
    output_log = args.evidence_dir / "fixture-command.log"
    log = args.fixture_log or output_log
    log.unlink(missing_ok=True)
    with output_log.open("w") as output:
        process = subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT,
                                   env=dict(os.environ, DISPLAY=args.display))

        def wait_for(marker):
            deadline = time.monotonic() + 30
            while time.monotonic() < deadline:
                if log.exists() and marker in log.read_text():
                    return
                assert process.poll() is None, f"fixture exited before {marker}"
                time.sleep(.025)
            raise AssertionError(f"timeout waiting for {marker}")

        try:
            wait_for("ANIMATION ADOPTION INITIAL READY")
            initial = x_capture(args.display, args.x11_library, args.evidence_dir / "initial.json",
                                "pomlet-animation-adoption-fixture")
            markers[0].touch()
            wait_for("ANIMATION ADOPTION PROGRESS READY")
            progress = x_capture(args.display, args.x11_library, args.evidence_dir / "progress.json",
                                 "pomlet-animation-adoption-fixture")
        finally:
            for marker in markers:
                marker.touch()
            status = process.wait(timeout=8)
            if log.exists():
                (args.evidence_dir / "fixture.log").write_text(log.read_text())
            for marker in markers:
                marker.unlink(missing_ok=True)

    if args.expect_stale:
        assert status == 21 and initial == progress
        assert "newTicks=0" in (args.evidence_dir / "fixture.log").read_text()
        print("BASELINE RED: retired owner stops, inherited owner never advances X pixels")
    else:
        assert status == 0 and initial != progress
        assert progress == {"0xff0000": 256, "0xff": 256}
        print("PASS: preserved animation epoch, timer ownership, X progress and negative controls")


if __name__ == "__main__":
    main()
