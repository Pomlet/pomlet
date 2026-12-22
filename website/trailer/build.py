#!/usr/bin/env python3
# Generate index.html from CUTS: full-bleed screen recordings cut back to back, each with its own camera move,
# then the end card.
import json, math, subprocess
from pathlib import Path

HERE = Path(__file__).parent

# One entry per cut: asset, seconds into the asset where the cut starts, seconds on screen, playback rate, and either
# camera keys [seconds into the cut, scale, centre x, centre y] (centre in the asset's pixels; scale 1 fills the frame)
# or ("follow", scale): a camera that eases after the pointer track recorded with the asset and zooms in on clicks.
CUTS = [
    ("download", 1.2, 1.3, 1.2, [[0, 1.2, 960, 540], [1.3, 1.5, 960, 520]]),
    ("download", 6.4, 1.8, 1.4, [[0, 2.6, 900, 150], [1.8, 2.9, 1150, 170]]),
    ("download", 8.8, 1.6, 1.0, [[0, 2.2, 1120, 215], [1.6, 2.5, 1120, 215]]),
    ("word", 12.5, 1.6, 1.0, [[0, 1.1, 960, 560], [1.6, 1.45, 960, 520]]),
    ("word", 24.0, 2.0, 1.0, [[0, 2.3, 900, 470], [2.0, 2.3, 900, 640]]),
    ("word", 34.0, 1.6, 1.0, [[0, 2.6, 900, 700], [1.6, 2.4, 950, 830]]),
    ("word", 52.4, 1.7, 1.0, ("follow", 2.4)),
    ("word", 54.6, 1.5, 1.0, ("follow", 2.4)),
    ("word", 58.7, 1.8, 1.0, ("follow", 2.2)),
    ("word", 62.0, 1.6, 1.0, [[0, 1.6, 960, 560], [1.6, 1.2, 960, 560]]),
    ("fl", 30.0, 1.6, 1.0, [[0, 1.3, 960, 540], [1.6, 1.6, 900, 520]]),
    ("fl", 57.0, 2.2, 1.2, ("follow", 2.0)),
    ("fl", 61.8, 1.6, 1.0, ("follow", 2.6)),
    ("fl", 64.0, 2.0, 1.0, [[0, 2.4, 600, 760], [2.0, 2.4, 760, 820]]),
    ("fl", 66.5, 2.0, 1.0, [[0, 2.0, 1300, 400], [2.0, 1.4, 1200, 520]]),
]
END = 3.5
PUNCH = 0.35


FPS = 15


def follow(name, offset, duration, rate, scale):
    """Camera keys that ease toward the recorded pointer and push in around its clicks."""
    track = json.loads((HERE / "assets" / f"{name}.track.json").read_text())
    clicks = [t for t, _, _, click in track if click]

    def pointer(t):
        before = [p for p in track if p[0] <= t] or track[:1]
        return before[-1][1], before[-1][2]

    x, y = pointer(offset - 1.0)
    zoom = scale
    keys = []
    for i in range(-15, int(duration * FPS) + 1):
        t = offset + i / FPS * rate
        px, py = pointer(t)
        x += (px - x) * 0.12
        y += (py - y) * 0.12
        push = max([math.exp(-((t - c) / 0.45) ** 2) for c in clicks] + [0])
        zoom += (scale * (1 + 0.25 * push) - zoom) * 0.15
        if i >= 0:
            keys.append([round(i / FPS, 3), round(zoom, 3), round(x, 1), round(y, 1)])
    return keys


def size(name):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
                          "-of", "csv=p=0", HERE / "assets" / f"{name}.mp4"], capture_output=True, text=True, check=True)
    return [int(v) for v in out.stdout.strip().split(",")]


cuts, at = [], 0.0
for i, (name, offset, duration, rate, keys) in enumerate(CUTS):
    width, height = size(name)
    smooth = isinstance(keys, tuple)
    if smooth:
        keys = follow(name, offset, duration, rate, keys[1])
    cuts.append(dict(id=f"cut{i}", name=name, start=round(at, 2), duration=duration, offset=offset, rate=rate,
                     width=width, height=height, keys=keys, smooth=smooth))
    at += duration
end_start = round(at, 2)
total = round(at + END, 2)

videos = "\n".join(
    f'      <video id="{c["id"]}" class="shot clip" src="assets/{c["name"]}.mp4" data-start="{c["start"]}" '
    f'data-duration="{c["duration"]}" data-playback-start="{c["offset"]}" data-playback-rate="{c["rate"]}" '
    f'data-track-index="{i % 2}" width="{c["width"]}" height="{c["height"]}" muted></video>'
    for i, c in enumerate(cuts))

page = (HERE / "template.html").read_text()
for key, value in {"TOTAL": str(total), "END_START": str(end_start), "END": str(END), "PUNCH": str(PUNCH),
                   "VIDEOS": videos, "CUTS": json.dumps(cuts)}.items():
    page = page.replace("{{" + key + "}}", value)
(HERE / "index.html").write_text(page)
print(f"{total}s", " ".join(f'{c["name"]}@{c["start"]}' for c in cuts), f"end@{end_start}")
