#!/usr/bin/env python3
# Generate index.html. The opener line, payoff line and end card are fixed in
# template.html. The desktop part between them is composed from stills of real screens (assets/ui/): the GNOME
# desktop, overview and search states, and each application window in each state. Only motion is synthesized here:
# the overview and window animations, a pointer on eased curves with presses, and a camera that holds each shot at a
# steady framing with at most one push-in, eased by a critically damped spring. Content changes are hard swaps timed to
# the pointer's clicks and the keystrokes, and shots change on hard cuts. Every frame is computed, so none can drop.
# The desktop then pulls out of the frame into a wall of desktops, and the end card fades back to the empty background
# so the loop is seamless.
import json
import math
import struct
from pathlib import Path

HERE = Path(__file__).parent
FPS = 60

# The opener line shows from OPENER; the desktop part starts at BEATS_AT, and times below are seconds from its start.
OPENER = 0.3
BEATS_AT = 2.4
SCREEN = (1920, 1080)
DESKTOP = (0, 0, 1920, 1080)
# GNOME's overview shows the work area (below the 32 px bar) as this thumbnail: x, y and scale.
THUMB = (206, 112, 1508 / 1920)
ACTIVITIES = (35, 16)
SEARCH_RESULT = (959, 170)

# Layers: id -> (image, parent, x, y). Windows and the work area are positioned in work-area coordinates (y - 32).
LAYERS = {
    "ov-0": ("ov-0", "view", 0, 0), "ov-w": ("ov-w", "view", 0, 0), "ov-wo": ("ov-wo", "view", 0, 0),
    "ov-wor": ("ov-wor", "view", 0, 0), "ov-word": ("ov-word", "view", 0, 0),
    "ov-wordwin": ("ov-wordwin", "view", 0, 0), "ov-f": ("ov-f", "view", 0, 0), "ov-fl": ("ov-fl", "view", 0, 0),
    "work": ("work", "ws", 0, 0),
    "gallery": ("word-gallery", "ws", 260, 18),
    "doc": ("word-doc", "ws", 210, 76), "insert": ("word-insert", "ws", 210, 76), "layout": ("word-layout", "ws", 210, 76),
    "fl-bar": ("bar", "flshot", 0, 0), "fl": ("fl", "flshot", 0, 32),
    "bar": ("bar", "view", 0, 0),
    "ppt-work": ("work", "ppt", 0, 32), "ppt-bar": ("bar", "ppt", 0, 0),
    "ppt-home": ("ppt-home", "ppt", 160, 67), "ppt-transitions": ("ppt-transitions", "ppt", 160, 67),
    "ppt-animations": ("ppt-animations", "ppt", 160, 67),
}
VISIBLE = {"work", "bar", "fl-bar", "fl", "ppt-work", "ppt-bar", "ppt-home"}
# Full-screen shots a cut switches between, drawn over the desktop.
SHOTS = ["flshot", "ppt"]
# Windows that morph into one another: drawn as a clipping box with the capture pinned top centre, so the box can take
# the other window's rect without scaling the capture.
MORPHING = {"gallery", "doc"}

# What happens, in order: (time, action, arguments). "point" moves the pointer to arrive at x, y by the time (a click
# or double-click lands then; "place" puts it there at once); "push" eases the camera in to a zoom held on a fixed
# point; "cut" shows a full-screen shot at once, at zoom 1 (or the least that fits the bounds given); the rest change
# layers.
SCRIPT = [
    (0.0, "point", 1180, 640, "move"),
    (0.95, "point", *ACTIVITIES, "click"),
    (0.95, "overview", "ov-0"),
    (1.45, "type", "ov-0", "ov-w"), (1.58, "type", "ov-w", "ov-wo"), (1.71, "type", "ov-wo", "ov-wor"),
    (1.84, "type", "ov-wor", "ov-word"),
    (2.65, "point", *SEARCH_RESULT, "click"),
    (2.65, "launch", "ov-word"),
    (2.67, "grow", "gallery"),
    (4.4, "point", 440, 712, "double"),
    (4.45, "morph", "gallery", "doc"),
    (4.95, "push", 1.5, 700, 330),
    (6.35, "point", 315, 185, "click"),
    (6.35, "swap", "doc", "insert"),
    (7.05, "point", 454, 185, "click"),
    (7.05, "swap", "insert", "layout"),
    (7.9, "cut", "flshot"),
    (7.9, "point", 1250, 640, "place"),
    (8.0, "push", 1.15, 900, 420),
    (9.9, "point", 1000, 430, "move"),
    (10.3, "cut", "ppt"),
    (10.3, "point", 1100, 640, "place"),
    (10.4, "push", 1.25, 760, 420),
    (11.6, "point", 420, 198, "click"),
    (11.6, "swap", "ppt-home", "ppt-transitions"),
    (12.3, "point", 524, 198, "click"),
    (12.3, "swap", "ppt-transitions", "ppt-animations"),
]
LENGTH = 13.2

# The pull-out after LENGTH: the frame, still showing the desktop with the camera settling, shrinks over PULL_OUT
# seconds into the centre screen of WALL, a 5x5 wall of desktops (screen x, y and width in the wall's pixels), until
# the wall shows at its scale.
PULL_OUT = 6.0
WALL = dict(asset="grid", size=(3840, 2160), screen=(1560, 877, 720), scale=0.6)
# The score is an edit of "The Chase" (THIRD-PARTY-NOTICES.md) with one splice, both sides cut on the same beat of
# a bar: the track up to the drop, which lands on the payoff line, then its final bars, so its own final hit lands on
# the end card and rings out under it. Times are seconds in the track.
SCORE_DROP = 75.662
SCORE_SPLICE = (76.568, 133.602)
SCORE_FINAL = 135.44
# The splice crossfades over a few milliseconds just before its kick.
SPLICE_FADE = 0.02
SPLICE_LEAD = 0.03
# After the pull-out: the payoff line over the wall from the drop, then the end card from the final hit, which fades
# back to the empty background.
PAYOFF = round(SCORE_SPLICE[0] - SCORE_DROP + SCORE_FINAL - SCORE_SPLICE[1], 4)
OUTRO = 3.4
# The frame on the 1920x1080 stage.
FRAME = (112, 63, 1696, 954)

# Camera: the spring's natural frequency (rad/s; critically damped, so it settles without overshoot in about
# 4.7 / OMEGA s).
OMEGA = 3.4
# Pointer: it arrives this long before a click, needs about this long per 1000 px, and bows its path sideways by this
# fraction of the distance.
ARRIVE = 0.14
PACE = 0.5
BOW = 0.08



def smooth(u):
    """Minimum-jerk easing: zero velocity and acceleration at both ends."""
    u = min(max(u, 0.0), 1.0)
    return u * u * u * (10 - 15 * u + 6 * u * u)


def frames():
    return range(round((LENGTH + PULL_OUT) * FPS) + 1)


def pointer_path():
    """Per-frame pointer (x, y, press) through the script's points."""
    stops = [(t, x, y, kind) for t, action, *args in SCRIPT if action == "point" for x, y, kind in [args]]
    moves = []
    for (t0, x0, y0, _), (t1, x1, y1, kind) in zip(stops, stops[1:]):
        if kind == "place":
            moves.append((t1, t1, (x1, y1), (x1, y1)))
            continue
        arrive = t1 - (ARRIVE if kind != "move" else 0)
        duration = min(0.3 + PACE * math.dist((x0, y0), (x1, y1)) / 1000, arrive - t0 - 0.05)
        moves.append((arrive - max(duration, 0.05), arrive, (x0, y0), (x1, y1)))
    presses = [(t, kind) for t, _, _, kind in stops if kind in ("click", "double")]

    out = []
    for i in frames():
        t = i / FPS
        x, y = stops[0][1:3]
        for t0, t1, a, b in moves:
            if t >= t1:
                x, y = b
            elif t > t0:
                u = smooth((t - t0) / (t1 - t0))
                dx, dy = b[0] - a[0], b[1] - a[1]
                bow = BOW * 4 * u * (1 - u)
                x, y = a[0] + dx * u - dy * bow, a[1] + dy * u + dx * bow
                break
        press = 0.0
        for at, kind in presses:
            for k in range(2 if kind == "double" else 1):
                p = (t - at + 0.04 - k * 0.15) / 0.16
                if 0 <= p <= 1:
                    press = max(press, math.sin(math.pi * p))
        out.append((x, y, press))
    return out


def camera_path():
    """Per-frame camera (zoom, centre x, centre y): a critically damped spring easing to the latest push since the last
    cut, kept inside the shot's bounds. A cut restarts the spring at zoom 1 on the shot's centre."""
    cuts = [(0.0, DESKTOP)] + [(t, args[1] if len(args) > 1 else DESKTOP) for t, action, *args in SCRIPT if action == "cut"]
    pushes = [(t, args) for t, action, *args in SCRIPT if action == "push"]

    def keep(zoom, x, y, rect):
        bx, by, bw, bh = rect
        hw, hh = SCREEN[0] / 2 / zoom, SCREEN[1] / 2 / zoom
        return min(max(x, bx + hw), bx + bw - hw), min(max(y, by + hh), by + bh - hh)

    def shot(t):
        return next((at, rect) for at, rect in reversed(cuts) if t >= at - 1e-9)

    def target(t):
        at, rect = shot(t)
        bx, by, bw, bh = rect
        zoom, x, y = next((p for when, p in reversed(pushes) if at - 1e-9 <= when <= t + 1e-9), (1.0, bx + bw / 2, by + bh / 2))
        zoom = max(zoom, SCREEN[0] / bw, SCREEN[1] / bh)
        return [zoom, *keep(zoom, x, y, rect)]

    state, velocity, out = target(0), [0.0, 0.0, 0.0], []
    cut_frames = {round(t * FPS) for t, _ in cuts}
    for i in frames():
        t = i / FPS
        goal = target(t)
        if i in cut_frames:
            state, velocity = goal, [0.0, 0.0, 0.0]
        steps = 10
        for _ in range(steps):
            dt = 1 / FPS / steps
            for k in range(3):
                velocity[k] += (OMEGA * OMEGA * (goal[k] - state[k]) - 2 * OMEGA * velocity[k]) * dt
                state[k] += velocity[k] * dt
        zoom = state[0]
        out.append((zoom, *keep(zoom, state[1], state[2], shot(t)[1])))
    return out


def ops():
    """The layer changes as [time, selector, from, to, duration, ease] (a set when duration is 0)."""
    thumb = dict(x=THUMB[0], y=THUMB[1], scale=THUMB[2])
    full = dict(x=0, y=32, scale=1)
    out = []
    for t, action, *args in SCRIPT:
        if action == "overview":
            out += [[t, f"#{args[0]}", None, dict(autoAlpha=1), 0, None],
                    [t, "#ws", full, thumb, 0.4, "power2.inOut"],
                    [t, "#bar", dict(opacity=1), dict(opacity=0), 0.25, "power1.out"]]
        elif action == "type":
            out += [[t, f"#{args[1]}", None, dict(autoAlpha=1), 0, None], [t, f"#{args[0]}", None, dict(autoAlpha=0), 0, None],
                    [t, "#ws", None, dict(autoAlpha=0), 0, None]]
        elif action == "launch" and len(args) > 1:
            # Launched over other windows: the new window grows over the overview, which stays until it has grown;
            # the windows it replaces leave with the overview, then the wallpaper fades in around the new window.
            out += [[t, "#ws", None, dict(**full, autoAlpha=1), 0, None], [t, "#work", None, dict(opacity=0), 0, None]]
            out += [[t, f"#{name}", None, dict(autoAlpha=0), 0, None] for name in args[1:]]
            out += [[t + 0.42, "#work", dict(opacity=0), dict(opacity=1), 0.3, "power1.out"],
                    [t + 0.42, "#bar", dict(opacity=0), dict(opacity=1), 0.3, "power1.in"],
                    [t + 0.72, f"#{args[0]}", None, dict(autoAlpha=0), 0, None]]
        elif action == "launch":
            # The desktop returns at full size by fading its wallpaper in over the overview, beneath the new window.
            out += [[t, "#ws", None, dict(**full, autoAlpha=1), 0, None],
                    [t, "#work", dict(opacity=0), dict(opacity=1), 0.3, "power1.out"],
                    [t, "#bar", dict(opacity=0), dict(opacity=1), 0.3, "power1.in"],
                    [t + 0.3, f"#{args[0]}", None, dict(autoAlpha=0), 0, None]]
        elif action == "grow":
            # The window grows out of the clicked search result.
            _, _, x, y = LAYERS[args[0]]
            w, h = image_size(LAYERS[args[0]][0])
            dx, dy = SEARCH_RESULT[0] - (x + w / 2), SEARCH_RESULT[1] - 32 - (y + h / 2)
            out.append([t, f"#{args[0]}", dict(x=dx, y=dy, scale=0.06, autoAlpha=0),
                        dict(x=0, y=0, scale=1, autoAlpha=1), 0.42, "power3.out"])
        elif action == "open":
            out.append([t, f"#{args[0]}", dict(autoAlpha=0, scale=0.9), dict(autoAlpha=1, scale=1), 0.3, "power2.out"])
        elif action == "morph":
            # One window becomes the other: both boxes move to the new window's rect while the new one fades in on top.
            (_, _, x0, y0), (_, _, x1, y1) = LAYERS[args[0]], LAYERS[args[1]]
            (w0, h0), (w1, h1) = image_size(LAYERS[args[0]][0]), image_size(LAYERS[args[1]][0])
            start, end = dict(left=x0, top=y0, width=w0, height=h0), dict(left=x1, top=y1, width=w1, height=h1)
            out += [[t, f"#{args[0]}", start, end, 0.4, "power2.inOut"],
                    [t, f"#{args[1]}", dict(**start, autoAlpha=0), dict(**end, autoAlpha=1), 0.4, "power2.inOut"],
                    [t + 0.4, f"#{args[0]}", None, dict(autoAlpha=0), 0, None]]
        elif action == "close":
            out.append([t, f"#{args[0]}", dict(autoAlpha=1, scale=1), dict(autoAlpha=0, scale=0.92), 0.2, "power2.in"])
        elif action == "swap":
            out += [[t, f"#{args[1]}", None, dict(autoAlpha=1), 0, None], [t, f"#{args[0]}", None, dict(autoAlpha=0), 0, None]]
        elif action == "show":
            out.append([t, f"#{args[0]}", None, dict(autoAlpha=1), 0, None])
        elif action == "cut":
            out += [[t, f"#{name}", None, dict(autoAlpha=int(name == args[0])), 0, None] for name in SHOTS]
    return out


def image_size(name):
    with open(HERE / "assets" / "ui" / f"{name}.png", "rb") as f:
        return struct.unpack(">II", f.read(24)[16:24])


def layer_html():
    html = {"view": [], "ws": [], **{name: [] for name in SHOTS}}
    for name, (image, parent, x, y) in LAYERS.items():
        hidden = "" if name in VISIBLE else " visibility: hidden; opacity: 0;"
        if parent in SHOTS and image not in ("work", "bar") and x:
            hidden += " box-shadow: 0 10px 40px rgba(0, 0, 0, 0.55);"
        if name in MORPHING:
            w, h = image_size(image)
            html[parent].append(f'<div id="{name}" class="layer win" style="left: {x}px; top: {y}px; width: {w}px; height: {h}px;{hidden}">'
                                f'<img src="assets/ui/{image}.png" /></div>')
        else:
            html[parent].append(f'<img id="{name}" class="layer" src="assets/ui/{image}.png" style="left: {x}px; top: {y}px;{hidden}" />')
    shots = [f'<div id="{name}" class="shot">\n              ' + "\n              ".join(html.pop(name)) + "\n            </div>"
             for name in SHOTS]
    return {**{k: "\n            ".join(v) for k, v in html.items()}, "shots": "\n            ".join(shots)}


pointer = pointer_path()
camera = camera_path()
desktop = dict(start=BEATS_AT, duration=LENGTH, ops=ops(),
               pointer=[[round(x, 2), round(y, 2), round(p, 3)] for x, y, p in pointer],
               camera=[[round(z, 5), round(x, 2), round(y, 2)] for z, x, y in camera])

last = dict(start=round(BEATS_AT + LENGTH, 4), duration=PULL_OUT)
wall = (f'          <video id="wall" class="clip" src="assets/{WALL["asset"]}.mp4" data-start="{last["start"]}" '
        f'data-duration="{PULL_OUT + PAYOFF}" data-track-index="4" width="{WALL["size"][0]}" height="{WALL["size"][1]}" muted></video>')
payoff = round(last["start"] + PULL_OUT, 4)
outro = round(payoff + PAYOFF, 4)
total = round(outro + OUTRO, 4)

layers = layer_html()
page = (HERE / "template.html").read_text()
for key, value in {"TOTAL": total, "VIEW": layers["view"], "WS": layers["ws"], "SHOTS": layers["shots"],
                   "WALL": wall, "OPENER": OPENER, "BEATS_AT": BEATS_AT, "PAYOFF": payoff, "PAYOFF_IN": round(payoff - 0.6, 4),
                   "PAYOFF_SHOWN": round(PAYOFF + 0.6, 4), "OUTRO_START": outro, "OUTRO": OUTRO,
                   "DESKTOP": json.dumps(desktop, separators=(",", ":")), "LAST": json.dumps(last),
                   "WALL_CONFIG": json.dumps(WALL), "FRAME": json.dumps(FRAME), "SCREEN": json.dumps(SCREEN),
                   "FPS": FPS}.items():
    page = page.replace("{{" + key + "}}", str(value))
(HERE / "index.html").write_text(page)

# The audio filter that cuts the score from the track (input 1 of the final encode) to the trailer's length.
start = SCORE_DROP - payoff
cut = SCORE_SPLICE[0] - SPLICE_LEAD
score = (f"[1:a]atrim=start={start:.4f}:end={cut + SPLICE_FADE / 2:.4f},asetpts=PTS-STARTPTS[a];"
         f"[1:a]atrim=start={SCORE_SPLICE[1] - SPLICE_LEAD - SPLICE_FADE / 2:.4f},asetpts=PTS-STARTPTS[b];"
         f"[a][b]acrossfade=d={SPLICE_FADE}:c1=tri:c2=tri,atrim=end={total},afade=t=in:d=0.4,"
         f"afade=t=out:st={total - 1.0:.4f}:d=1.0,loudnorm=I=-16:TP=-1.5[score]")
(HERE / "score.txt").write_text(score + "\n")
print(f"{total}s desktop@{BEATS_AT} pull-out@{last['start']} payoff@{payoff} outro@{outro}")
