#!/bin/sh
# Pack the Darling of a built CMake tree, installed under /usr, as the source of the distributions'
# pomlet-darling packages. Its programs find the rest of Darling next to themselves, so it moves
# from the build's /usr/local. The libraries of dist/darling/libs.sh go into Darling's system root,
# which prefixes overlay, so its Linux programs find them relative to themselves in a prefix too.
# Prints the archive's checksum and path.
# BUILD is a built CMake tree, or the tree its `cmake --install` wrote (with usr/local).
# Usage: dist/darling/pack.sh [BUILD] [OUTPUT]
set -eu
build=${1:-build}
output=${2:-build/dist}
root=$(cd "$(dirname "$0")/../.." && pwd)
version=$(sed -n 's/^version = "\(.*\)"/\1/p' "$root/src/native/launcher/Cargo.toml" | head -1)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

if [ -d "$build/usr/local/libexec/darling" ]; then
    mkdir -p "$work/install/root/usr"
    cp -a "$build/usr/local" "$work/install/root/usr"
else
    python3 "$root/tools/runtime-image" "$build" --output "$work/install" --install-only >/dev/null
fi
tree="$work/pomlet-darling-$version"
mkdir -p "$tree" "$output"
mv "$work/install/root/usr/local" "$tree/usr"
sed -i 's|/usr/local/|/usr/|' "$tree/usr/lib/binfmt.d/darling.conf"
# Pomlet runs Darling in a user namespace of its own, so it needs no setuid root launcher.
chmod u-s "$tree/usr/bin/darling"
cp "$root/LICENSE" "$tree/COPYING"

[ -d "$output/darling-libs/lib" ] || sh "$root/dist/darling/libs.sh" "$output/darling-libs/sources" "$output/darling-libs" >/dev/null
system="$tree/usr/libexec/darling"
cp -a "$output/darling-libs/lib" "$system/usr/libexec/darling/lib"
patchelf --add-rpath '$ORIGIN/../usr/libexec/darling/lib' "$system/bin/mldr"
patchelf --add-rpath '$ORIGIN/lib' "$system/usr/libexec/darling/mldr"
patchelf --add-rpath '$ORIGIN/../libexec/darling/usr/libexec/darling/lib' "$tree/usr/bin/darlingserver"

# The Nix package pins the archive's hash, so commits that only change packaging/nix keep its time.
archive="$(realpath "$output")/pomlet-darling-$version-x86_64.tar.zst"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$(git -C "$root" log -1 --format=%ct -- . ':!packaging/nix')" \
    -C "$work" -c "pomlet-darling-$version" | zstd -q -T0 -19 > "$archive"
sha256sum "$archive"
