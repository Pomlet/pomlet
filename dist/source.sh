#!/bin/sh
# Pack the launcher and native helpers of a commit, with vendored crates, as the source of the
# distribution packages. Prints the archive's checksum and path.
# Usage: dist/source.sh [REV] [OUTPUT]
set -eu

rev=${1:-HEAD}
output=${2:-build/dist}
version=$(git show "$rev:src/native/launcher/Cargo.toml" | sed -n 's/^version = "\(.*\)"/\1/p' | head -1)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
tree="$work/pomlet-native-$version"
mkdir -p "$tree/.cargo" "$output"

git archive "$rev" src/native/launcher src/native/webview src/native/auth-session src/native/keystore | tar -x --strip-components=2 -C "$tree"
git show "$rev:LICENSE" > "$tree/keystore/COPYING"
cargo vendor --locked --versioned-dirs --manifest-path "$tree/launcher/Cargo.toml" --sync "$tree/keystore/Cargo.toml" --sync "$tree/webview/Cargo.toml" "$tree/vendor" \
    | sed "s|$tree/||" > "$tree/.cargo/config.toml"

archive="$(realpath "$output")/pomlet-native-$version.tar.gz"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$(git log -1 --format=%ct "$rev")" -C "$work" -c "pomlet-native-$version" | gzip -n > "$archive"
sha256sum "$archive"
