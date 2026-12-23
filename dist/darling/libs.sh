#!/bin/sh
# Build the host libraries Darling was built against that distributions do not all ship: ffmpeg 8
# (only its built-in codecs), libjpeg-turbo with the jpeg8 interface and libxml2 2.15. Runs in a
# Debian 13 container, the oldest glibc Pomlet supports, and installs them into OUTPUT/lib.
# Usage: dist/darling/libs.sh SOURCES OUTPUT
set -eu
sources=$(realpath "$1")
output=$(realpath -m "$2")
mkdir -p "$sources" "$output"

fetch() {
    [ -f "$sources/$2" ] || curl -fsSL "$1/$2" -o "$sources/$2"
    echo "$3  $sources/$2" | sha256sum -c --quiet
}
fetch https://ffmpeg.org/releases ffmpeg-8.0.1.tar.xz 05ee0b03119b45c0bdb4df654b96802e909e0a752f72e4fe3794f487229e5a41
fetch https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/2.1.5 libjpeg-turbo-2.1.5.tar.gz \
    bc12bc9dce55300c6bf4342bc233bcc26bd38bf289eedf147360d731c668ddaf
fetch https://download.gnome.org/sources/libxml2/2.15 libxml2-2.15.2.tar.xz \
    c8b9bc81f8b590c33af8cc6c336dbff2f53409973588a351c95f1c621b13d09d

podman run --rm -v "$sources:/sources:ro" -v "$output:/out" docker.io/library/debian:trixie sh -ec '
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends build-essential cmake nasm patchelf xz-utils >/dev/null
mkdir /work && cd /work
for archive in ffmpeg-8.0.1.tar.xz libjpeg-turbo-2.1.5.tar.gz libxml2-2.15.2.tar.xz; do tar -xf "/sources/$archive"; done

cd /work/ffmpeg-8.0.1
./configure --prefix=/usr --libdir=/out/lib --enable-shared --disable-static --disable-programs --disable-doc \
    --disable-autodetect --disable-network --disable-avdevice --disable-avfilter --disable-swscale >/dev/null
make -j"$(nproc)" >/dev/null
make install-libs >/dev/null

cmake -S /work/libjpeg-turbo-2.1.5 -B /work/jpeg -DCMAKE_BUILD_TYPE=Release -DWITH_JPEG8=ON -DENABLE_STATIC=OFF \
    -DWITH_TURBOJPEG=OFF -DCMAKE_INSTALL_LIBDIR=/out/lib >/dev/null
cmake --build /work/jpeg -j"$(nproc)" >/dev/null
cmake --install /work/jpeg >/dev/null

cmake -S /work/libxml2-2.15.2 -B /work/xml2 -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON \
    -DLIBXML2_WITH_ICU=OFF -DLIBXML2_WITH_ZLIB=OFF -DLIBXML2_WITH_PYTHON=OFF \
    -DLIBXML2_WITH_PROGRAMS=OFF -DLIBXML2_WITH_TESTS=OFF -DCMAKE_INSTALL_LIBDIR=/out/lib >/dev/null
cmake --build /work/xml2 -j"$(nproc)" >/dev/null
cmake --install /work/xml2 >/dev/null

# Only the shared libraries; the libraries among them find each other next to themselves.
find /out -mindepth 1 -maxdepth 1 ! -name lib -exec rm -rf {} +
find /out/lib -mindepth 1 ! -name "*.so.*" -exec rm -rf {} +
for library in /out/lib/*.so.*; do [ -L "$library" ] || patchelf --set-rpath "\$ORIGIN" "$library"; done
'
ls "$output/lib"
