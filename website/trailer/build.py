#!/usr/bin/env python3
# Generate index.html: the intro, one shot per entry of SHOTS (timed by its asset's length), the outro.
import html, json, subprocess
from pathlib import Path

HERE = Path(__file__).parent
FFPROBE = "ffprobe"

# (asset, step label, caption, detail)
SHOTS = [
    ("install", "1", "Install Pomlet", "Arch Linux · package built from dist/arch · pomlet setup"),
    ("download", "2", "Download Word", "The Mac installer, from Microsoft"),
    ("open", "3", "Open the installer", "Double-click the .pkg in Files"),
    ("launch", "4", "Start Word", "From the GNOME search, like any Linux app"),
    ("w-type", "", "Live editing", "Signed in to a Microsoft account"),
    ("w-ribbon", "", "Every ribbon tab", "Home, Insert, Layout, Review, View"),
    ("p-tour", "", "PowerPoint too", "Transitions and animations play"),
]
# Camera keys per asset: [seconds into the shot, scale, centre x, centre y], centre in 1920x1080 source pixels.
ZOOMS = {
    "install": [[1.4, 1.3, 955, 560]],
    "download": [[6.8, 1.0, 960, 540], [8.0, 2.0, 1150, 210]],
    "open": [[2.6, 1.7, 960, 560], [5.4, 1.35, 960, 440]],
    "launch": [[1.6, 1.8, 960, 200], [4.4, 1.0, 960, 540]],
}
INTRO, OUTRO, FADE = 3.0, 4.5, 0.4


def length(name):
    out = subprocess.run([FFPROBE, "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
                          HERE / "assets" / f"{name}.mp4"], capture_output=True, text=True, check=True)
    return round(float(out.stdout), 2)


shots, at = [], INTRO
for name, step, caption, detail in SHOTS:
    if not (HERE / "assets" / f"{name}.mp4").exists():
        continue
    duration = length(name)
    shots.append(dict(name=name, step=step, caption=caption, detail=detail, start=round(at, 2), duration=duration))
    at += duration
total = round(at + OUTRO, 2)

videos = "\n".join(
    f'            <video id="v-{s["name"]}" class="clip" src="assets/{s["name"]}.mp4" data-start="{s["start"]}" '
    f'data-duration="{s["duration"]}" muted></video>' for s in shots)
captions = "\n".join(
    f'      <div id="c-{s["name"]}" class="cap clip" data-start="{s["start"]}" data-duration="{s["duration"]}" '
    f'data-track-index="3">' + (f'<span class="step">{s["step"]}</span>' if s["step"] else "")
    + f'<div><div class="big">{html.escape(s["caption"])}</div><div class="small">{html.escape(s["detail"])}</div></div></div>'
    for s in shots)

page = (HERE / "template.html").read_text()
for key, value in {"TOTAL": str(total), "INTRO": str(INTRO), "OUTRO": str(OUTRO), "FRAME_END": str(round(at, 2)),
                   "FRAME_DURATION": str(round(at - INTRO, 2)), "FADE": str(FADE),
                   "VIDEOS": videos, "CAPTIONS": captions,
                   "SHOTS": json.dumps([[s["name"], s["start"]] for s in shots]),
                   "ZOOMS": json.dumps({s["name"]: [[s["start"] + k[0], *k[1:]] for k in ZOOMS.get(s["name"], [])] for s in shots})}.items():
    page = page.replace("{{" + key + "}}", value)
(HERE / "index.html").write_text(page)
print(f"{total}s", " ".join(f'{s["name"]}@{s["start"]}' for s in shots))
