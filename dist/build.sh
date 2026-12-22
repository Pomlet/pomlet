#!/bin/sh
# Build Pomlet's package for this distribution from the checkout and install it: Arch, Debian,
# Ubuntu, Fedora or Gentoo. Installing dependencies and the package asks for sudo.
# Usage: dist/build.sh [--no-install]
set -eu

install=yes
[ "${1:-}" = --no-install ] && install=no
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/build/dist"

. /etc/os-release
family=
for id in $ID ${ID_LIKE:-}; do
    case $id in
    arch | debian | fedora | gentoo)
        family=$id
        break
        ;;
    ubuntu) family=debian; break ;;
    esac
done
[ -n "$family" ] || { echo "dist/build.sh: no package for $ID; see the README to build with Nix" >&2; exit 1; }

for tool in git cargo; do
    command -v "$tool" >/dev/null || { echo "dist/build.sh: install $tool first" >&2; exit 1; }
done
cd "$root"
tarball=$(sh dist/source.sh HEAD "$out" | cut -d' ' -f3)
version=$(basename "$tarball" .tar.gz | sed 's/^pomlet-native-//')
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

case $family in
arch)
    cp dist/arch/PKGBUILD "$tarball" "$work"
    sed -i "s/^sha256sums=.*/sha256sums=('$(sha256sum "$tarball" | cut -d' ' -f1)')/" "$work/PKGBUILD"
    (cd "$work" && PKGDEST="$out" makepkg -sf --noconfirm)
    package=$(ls -t "$out"/pomlet-"$version"-*.pkg.tar.zst | head -1)
    [ $install = yes ] && sudo pacman -U --noconfirm "$package"
    ;;
debian)
    tar -xzf "$tarball" -C "$work"
    cp -r dist/debian "$work/pomlet-native-$version/debian"
    command -v mk-build-deps >/dev/null || sudo apt-get install -y --no-install-recommends devscripts equivs
    (cd "$work/pomlet-native-$version" &&
        sudo mk-build-deps -i -r -t 'apt-get -y --no-install-recommends' debian/control &&
        sudo rm -f pomlet-build-deps_* &&
        dpkg-buildpackage -b -us -uc)
    cp "$work"/pomlet_*.deb "$out"
    package=$(ls "$out"/pomlet_"$version"-*.deb | head -1)
    [ $install = yes ] && sudo apt-get install -y "$package"
    ;;
fedora)
    command -v rpmbuild >/dev/null || sudo dnf install -y rpm-build 'dnf-command(builddep)'
    sudo dnf builddep -y dist/rpm/pomlet.spec
    rpmbuild -bb --define "_sourcedir $out" --define "_rpmdir $work" dist/rpm/pomlet.spec
    cp "$work"/x86_64/pomlet-"$version"-*.rpm "$out"
    package=$(ls "$out"/pomlet-"$version"-*.rpm | head -1)
    [ $install = yes ] && sudo dnf install -y "$package"
    ;;
gentoo)
    distdir=$(portageq distdir)
    sudo cp "$tarball" "$distdir"
    sudo mkdir -p /etc/portage/repos.conf
    printf '[pomlet]\nlocation = %s/dist/gentoo\n' "$root" | sudo tee /etc/portage/repos.conf/pomlet.conf >/dev/null
    sudo ebuild "dist/gentoo/app-emulation/pomlet/pomlet-$version.ebuild" manifest
    package=app-emulation/pomlet
    if [ $install = yes ]; then
        sudo emerge --ask --autounmask=y --autounmask-continue "=$package-$version"
    else
        sudo emerge --buildpkgonly --autounmask=y --autounmask-continue "=$package-$version"
    fi
    ;;
esac
echo "dist/build.sh: built $package"
