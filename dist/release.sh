#!/bin/sh
# Build the release assets into OUTPUT: the native and Darling source archives, the Debian, RPM and
# Arch packages of pomlet and pomlet-darling, install.sh and SHA256SUMS. The packages build in
# clean containers: Debian 13, Fedora 44 and Arch, the oldest base each format supports.
# BUILD is a built Darling CMake tree, or its `cmake --install` tree (see dist/darling/pack.sh).
# Usage: dist/release.sh BUILD [OUTPUT]
set -eu
build=$1
output=$(realpath -m "${2:-build/release}")
root=$(cd "$(dirname "$0")/.." && pwd)
cpus=${CPUS:-0-7}
mkdir -p "$output"
cd "$root"

native=$(sh dist/source.sh HEAD "$output")
sh dist/darling/pack.sh "$build" "$output" >/dev/null
version=$(basename "${native##* }" .tar.gz | sed 's/^pomlet-native-//')

container() {
    podman run --rm --rmi --cpuset-cpus="$cpus" -v "$root/dist:/dist:ro" -v "$output:/out" \
        -e VERSION="$version" "$1" bash -ec "$2" > "$output/$3.log" 2>&1 ||
        { tail -30 "$output/$3.log"; exit 1; }
}

container docker.io/library/debian:trixie '
apt-get update -qq
apt-get install -y -qq --no-install-recommends build-essential devscripts equivs zstd >/dev/null
mkdir /work && cd /work
tar -xzf /out/pomlet-native-$VERSION.tar.gz
tar --zstd -xf /out/pomlet-darling-$VERSION-x86_64.tar.zst
cp -r /dist/debian pomlet-native-$VERSION/debian
cp -r /dist/debian-darling pomlet-darling-$VERSION/debian
for tree in pomlet-native-$VERSION pomlet-darling-$VERSION; do
    (cd $tree && mk-build-deps -i -r -t "apt-get -y -qq --no-install-recommends" debian/control >/dev/null &&
        dpkg-buildpackage -b -us -uc)
done
cp pomlet_$VERSION-1_amd64.deb pomlet-darling_$VERSION-1_amd64.deb /out' debian

container registry.fedoraproject.org/fedora:44 '
dnf install -y -q rpm-build "dnf-command(builddep)"
for spec in pomlet pomlet-darling; do
    dnf builddep -y -q /dist/rpm/$spec.spec
    rpmbuild -bb --define "_sourcedir /out" --define "_rpmdir /work" --define "dist %{nil}" /dist/rpm/$spec.spec
done
cp /work/x86_64/pomlet-$VERSION-1.x86_64.rpm /work/x86_64/pomlet-darling-$VERSION-1.x86_64.rpm /out' fedora

container docker.io/library/archlinux:latest '
pacman -Syu --noconfirm --needed -q base-devel >/dev/null
useradd -m builder
echo "builder ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/builder
install -d -o builder /work/packages
for package in pomlet:/dist/arch/PKGBUILD:pomlet-native-$VERSION.tar.gz pomlet-darling:/dist/arch/darling/PKGBUILD:pomlet-darling-$VERSION-x86_64.tar.zst; do
    IFS=: read -r name pkgbuild source <<EOF
$package
EOF
    install -d -o builder /work/$name
    sed "s/^sha256sums=.*/sha256sums=($(sha256sum /out/$source | cut -d" " -f1))/" $pkgbuild > /work/$name/PKGBUILD
    install -o builder /out/$source /work/$name
    (cd /work/$name && sudo -u builder PKGDEST=/work/packages makepkg -s --noconfirm)
done
cp /work/packages/pomlet-$VERSION-1-x86_64.pkg.tar.zst /work/packages/pomlet-darling-$VERSION-1-x86_64.pkg.tar.zst /out' arch

cp dist/install.sh "$output"
cd "$output"
sha256sum ./*.tar.gz ./*.tar.zst ./*.deb ./*.rpm install.sh | sed 's| \./| |' > SHA256SUMS
cat SHA256SUMS
