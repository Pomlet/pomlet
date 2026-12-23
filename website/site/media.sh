#!/usr/bin/env bash
# Encode the trailer and the feature clip for the web: media.sh TRAILER_DIR OUTPUT_DIR
# TRAILER_DIR is the trailer project: the rendered trailer.mp4 and the recordings under assets/.
# POSTER is the second of the trailer that its poster shows.
set -euo pipefail

trailer=$1
out=$2
poster=${POSTER:-0}
mkdir -p "$out"

ff() { ffmpeg -v error -y "$@"; }

# Every video comes as WebM (VP9, Opus), which every browser decodes itself, and as H.264 MP4 for the rest.
vp9() { ff "$@" -c:v libvpx-vp9 -b:v 0 -row-mt 1 -deadline good -cpu-used 2; }

# The page plays the trailer muted on a loop, so its web encodes carry no audio; trailer-full keeps the score.
ff -i "$trailer/trailer.mp4" -an -c:v libx264 -preset slow -crf 24 -pix_fmt yuv420p -movflags +faststart "$out/trailer.mp4"
vp9 -i "$trailer/trailer.mp4" -an -crf 36 "$out/trailer.webm"
vp9 -i "$trailer/trailer.mp4" -crf 34 -c:a libopus -b:a 128k "$out/trailer-full.webm"
ff -ss "$poster" -i "$trailer/trailer.mp4" -frames:v 1 -vf scale=1600:-2:flags=lanczos -q:v 3 "$out/trailer.jpg"

# The Word ribbon at the recording's own pixels, so its labels stay readable.
crop=crop=1120:630:400:180
ff -ss 57 -t 5.5 -i "$trailer/assets/word.mp4" -an -vf "$crop" -c:v libx264 -preset slow -crf 24 -movflags +faststart "$out/feature.mp4"
vp9 -ss 57 -t 5.5 -i "$trailer/assets/word.mp4" -an -vf "$crop" -crf 34 "$out/feature.webm"
ff -ss 59.5 -i "$trailer/assets/word.mp4" -frames:v 1 -vf "$crop" -q:v 3 "$out/feature.jpg"

# The launcher and file manager stills of the desktop integration section, cropped to the part they show.
ff -i "$trailer/assets/ui/ov-word.png" -vf crop=600:260:660:35 -c:v libwebp -quality 90 "$out/launcher.webp"
ff -i "$trailer/assets/ui/open-with.png" -vf crop=700:490:300:84 -c:v libwebp -quality 90 "$out/open-with.webp"
