#!/usr/bin/env bash
# Encode the trailer and its clips for the web: media.sh DEMO_DIR OUTPUT_DIR
set -euo pipefail

demo=$1
out=$2
mkdir -p "$out"

ff() { ffmpeg -v error -y "$@"; }

ff -i "$demo/pomlet-demo-final.mp4" -vf scale=1280:-2 -c:v libx264 -preset slow -crf 26 -c:a aac -b:a 96k -movflags +faststart "$out/trailer.mp4"
ff -ss 17.5 -i "$demo/pomlet-demo-final.mp4" -frames:v 1 -vf scale=1280:-2 -q:v 4 "$out/trailer.jpg"

for pair in type:w-type ribbon:w-ribbon slides:p-tour; do
  name=${pair%%:*}
  clip="$demo/video/assets/${pair#*:}.mp4"

  ff -i "$clip" -an -vf scale=1024:-2 -c:v libx264 -preset slow -crf 28 -movflags +faststart "$out/$name.mp4"
  ff -sseof -0.3 -i "$clip" -frames:v 1 -vf scale=1024:-2 -q:v 4 "$out/$name.jpg"
done
