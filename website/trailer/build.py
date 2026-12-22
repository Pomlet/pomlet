#!/usr/bin/env python3
# Generate index.html: the intro, one full-frame shot per entry of SHOTS, the split view of TILES, the outro.
# Shots and the split view are timed by their assets' lengths.
import html, json, subprocess
from pathlib import Path

HERE = Path(__file__).parent
FFPROBE = "ffprobe"

# (asset, step label, caption, detail)
SHOTS = [
    ("install", "1", "Install Pomlet", "Arch Linux · package and runtime image built beforehand from this repository"),
    ("open", "2", "Install a Mac application", "Double-click the installer package in Files"),
]
# (asset, application, how it was opened), shown together after the shots.
TILES = [
    ("word", "Word", "a .docx from Files"),
    ("powerpoint", "PowerPoint", "a .pptx from Files"),
    ("flstudio", "FL Studio", "from the app grid"),
]
SPLIT = ("3", "Open them from the desktop", "Documents from Files, FL Studio from the app grid")
# Camera keys per asset: [seconds into the shot, scale, centre x, centre y], centre in 1920x1080 source pixels.
ZOOMS = {
    "install": [[0.7, 1.3, 955, 560]],
    "open": [[1.0, 1.7, 960, 560], [3.8, 1.35, 960, 440]],
}
INTRO, OUTRO, FADE = 3.0, 4.5, 0.4


def length(name):
    out = subprocess.run([FFPROBE, "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
                          HERE / "assets" / f"{name}.mp4"], capture_output=True, text=True, check=True)
    return round(float(out.stdout), 2)


def caption(cid, start, duration, step, big, small):
    return (f'      <div id="c-{cid}" class="cap clip" data-start="{start}" data-duration="{duration}" data-track-index="3">'
            f'<span class="step">{step}</span><div><div class="big">{html.escape(big)}</div>'
            f'<div class="small">{html.escape(small)}</div></div></div>')


shots, at = [], INTRO
for name, step, big, small in SHOTS:
    duration = length(name)
    shots.append(dict(name=name, step=step, big=big, small=small, start=round(at, 2), duration=duration))
    at += duration
frame_end = round(at, 2)

split_start = frame_end
split_duration = max(length(name) for name, *_ in TILES)
at += split_duration
total = round(at + OUTRO, 2)

videos = "\n".join(
    f'        <video id="v-{s["name"]}" class="clip" src="assets/{s["name"]}.mp4" data-start="{s["start"]}" '
    f'data-duration="{s["duration"]}" muted></video>' for s in shots)
tiles = "\n".join(
    f'        <figure class="tile"><video id="v-{name}" class="clip" src="assets/{name}.mp4" data-start="{split_start}" '
    f'data-duration="{split_duration}" muted></video>'
    f'<figcaption><b>{html.escape(app)}</b> · {html.escape(how)}</figcaption></figure>'
    for name, app, how in TILES)
captions = "\n".join(caption(s["name"], s["start"], s["duration"], s["step"], s["big"], s["small"]) for s in shots)

page = (HERE / "template.html").read_text()
for key, value in {"TOTAL": str(total), "INTRO": str(INTRO), "OUTRO": str(OUTRO), "FADE": str(FADE),
                   "FRAME_END": str(frame_end), "FRAME_DURATION": str(round(frame_end - INTRO, 2)),
                   "SPLIT_START": str(split_start), "SPLIT_DURATION": str(split_duration),
                   "SPLIT_END": str(round(at, 2)), "VIDEOS": videos, "TILES": tiles, "CAPTIONS": captions,
                   "SPLIT_STEP": SPLIT[0], "SPLIT_BIG": html.escape(SPLIT[1]), "SPLIT_SMALL": html.escape(SPLIT[2]),
                   "SHOTS": json.dumps([[s["name"], s["start"]] for s in shots]),
                   "ZOOMS": json.dumps({s["name"]: [[s["start"] + k[0], *k[1:]] for k in ZOOMS.get(s["name"], [])] for s in shots})}.items():
    page = page.replace("{{" + key + "}}", value)
(HERE / "index.html").write_text(page)
print(f"{total}s", " ".join(f'{s["name"]}@{s["start"]}' for s in shots), f"split@{split_start}+{split_duration}")
