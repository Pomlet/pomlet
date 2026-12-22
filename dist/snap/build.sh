#!/bin/sh
# Build the Pomlet snap from the native source of a commit and a Darling archive that
# dist/darling/pack.sh packed. Extra arguments go to snapcraft, e.g. --destructive-mode on
# Ubuntu 26.04. Prints the snap's path.
# Usage: dist/snap/build.sh DARLING_ARCHIVE [SNAPCRAFT_ARGUMENT...]
set -eu
darling=$(realpath "$1")
shift
root=$(cd "$(dirname "$0")/../.." && pwd)
output="$root/build/dist"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

native=$(sh "$root/dist/source.sh" HEAD "$output" | cut -d' ' -f3)
mkdir -p "$work/snap" "$work/pomlet-native" "$work/pomlet-darling"
cp "$root/dist/snap/snapcraft.yaml" "$work/snap"
tar -xzf "$native" -C "$work/pomlet-native" --strip-components=1
tar --zstd -xf "$darling" -C "$work/pomlet-darling" --strip-components=1

(cd "$work" && snapcraft pack "$@")
mv "$work"/pomlet_*.snap "$output"
ls "$output"/pomlet_*.snap
