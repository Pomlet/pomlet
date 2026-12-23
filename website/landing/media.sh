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

# The page plays the trailer muted on a loop, so its web encodes carry no audio; trailer-full.mp4 keeps the score.
ff -i "$trailer/trailer.mp4" -an -c:v libx264 -preset slow -crf 24 -pix_fmt yuv420p -movflags +faststart "$out/trailer.mp4"
cp "$trailer/trailer.mp4" "$out/trailer-full.mp4"
ff -ss "$poster" -i "$trailer/trailer.mp4" -frames:v 1 -vf scale=1600:-2:flags=lanczos -q:v 3 "$out/trailer.jpg"

# The Word ribbon at the recording's own pixels, so its labels stay readable.
crop=crop=1120:630:400:180
ff -ss 57 -t 5.5 -i "$trailer/assets/word.mp4" -an -vf "$crop" -c:v libx264 -preset slow -crf 24 -movflags +faststart "$out/feature.mp4"
ff -ss 59.5 -i "$trailer/assets/word.mp4" -frames:v 1 -vf "$crop" -q:v 3 "$out/feature.jpg"
