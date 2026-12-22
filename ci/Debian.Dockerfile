# this Dockerfile must be built using the following command:
#     docker build -f ../ci/Debian.Dockerfile .
# this command must be run while in the `debian` directory in the root of the repo.
ARG BASE_IMAGE=ubuntu:jammy

# The Swift overlays need a Linux swiftc, SHA-pinned and kept
# in its own cached stage. The macOS runtime comes from the swift submodule (Git
# LFS). The toolchain is the Ubuntu 24.04 build, so use BASE_IMAGE=ubuntu:noble.
# Keep SWIFT_VERSION at the release of that prebuilt runtime: the overlays import
# its stdlib interfaces, so bump both together.
FROM $BASE_IMAGE AS swift
ARG SWIFT_VERSION=6.3.3
ARG SWIFT_LINUX_SHA256=da8272a5fddccd65b1529ed0e52e04526e2eadd4237d58d6220efeb973c6cd19
RUN apt-get -y update && DEBIAN_FRONTEND=noninteractive apt-get -y install --no-install-recommends ca-certificates curl libarchive-tools
WORKDIR /tmp/swift
RUN curl -fsSLo linux.tar.gz "https://download.swift.org/swift-$SWIFT_VERSION-release/ubuntu2404/swift-$SWIFT_VERSION-RELEASE/swift-$SWIFT_VERSION-RELEASE-ubuntu24.04.tar.gz" \
 && echo "$SWIFT_LINUX_SHA256  linux.tar.gz" | sha256sum -c \
 && mkdir -p "/opt/swift-$SWIFT_VERSION" && tar -xzf linux.tar.gz -C "/opt/swift-$SWIFT_VERSION" --strip-components 1 && rm -rf /tmp/swift

# Rust components built for the Darling target (src/libaks/client) need cargo and
# Rust's prebuilt x86_64-apple-darwin std, SHA-pinned in a cached stage of their own.
FROM $BASE_IMAGE AS rust
ARG RUST_VERSION=1.100.1
ARG RUST_DATE=2026-11-27
ARG RUST_LINUX_SHA256=cf0d1dc00dbccc0bc63ec0bdb3da8bafe3e969cb3fbfa36dc5e6205467a50fea
ARG RUST_STD_DARWIN_SHA256=c3e882195d02fc6af0444a67e2929431f041d867ca1018a853acb61052108c4c
RUN apt-get -y update && DEBIAN_FRONTEND=noninteractive apt-get -y install --no-install-recommends ca-certificates curl xz-utils
WORKDIR /tmp/rust
RUN curl -fsSLo rust.tar.xz "https://static.rust-lang.org/dist/$RUST_DATE/rust-$RUST_VERSION-x86_64-unknown-linux-gnu.tar.xz" \
 && curl -fsSLo std.tar.xz "https://static.rust-lang.org/dist/$RUST_DATE/rust-std-$RUST_VERSION-x86_64-apple-darwin.tar.xz" \
 && printf '%s  rust.tar.xz\n%s  std.tar.xz\n' "$RUST_LINUX_SHA256" "$RUST_STD_DARWIN_SHA256" | sha256sum -c \
 && mkdir rust std && tar -xJf rust.tar.xz -C rust --strip-components 1 && tar -xJf std.tar.xz -C std --strip-components 1 \
 && rust/install.sh --prefix=/opt/rust --components=rustc,cargo,rust-std-x86_64-unknown-linux-gnu --disable-ldconfig \
 && std/install.sh --prefix=/opt/rust --disable-ldconfig && rm -rf /tmp/rust

FROM $BASE_IMAGE
LABEL name=darling-build-image version=0.1.0
ARG DEBIAN_FRONTEND="noninteractive"
RUN cp /etc/apt/sources.list /etc/apt/sources.list.d/sources-src.list && sed -i 's|deb http|deb-src http|g' /etc/apt/sources.list.d/sources-src.list
RUN apt-get -y update
RUN apt-get -y install cmake clang bison flex libfuse-dev libudev-dev pkg-config libc6-dev-i386 gcc-multilib libcairo2-dev libgl1-mesa-dev libglu1-mesa-dev libtiff5-dev libfreetype6-dev git git-lfs libelf-dev libxml2-dev libegl1-mesa-dev libfontconfig1-dev libbsd-dev libxrandr-dev libxi-dev libxcursor-dev libgif-dev libavutil-dev libpulse-dev libavformat-dev libavcodec-dev libswresample-dev libdbus-1-dev libxkbfile-dev libssl-dev llvm-dev libvulkan-dev ruby perl gperf unifdef python3 python3-fonttools && apt clean -y
RUN apt-get -y install lsb-release && apt clean -y
RUN apt-get -y install devscripts equivs debhelper && apt clean -y
COPY control /control
RUN mk-build-deps -i -r -t "apt-get --no-install-recommends -y" /control && apt clean -y
RUN rm /control
RUN apt-get -y install ccache && apt clean -y
RUN apt-get -y install wget gpg ca-certificates && apt clean -y

RUN if [ "$(clang --version | head -n 1 | cut -d ' ' -f 3 | cut -d '.' -f 1)" -lt 11 ]; then \
      wget -O - https://apt.llvm.org/llvm-snapshot.gpg.key | apt-key add - && \
      echo "deb http://apt.llvm.org/$(lsb_release -cs)/ llvm-toolchain-$(lsb_release -cs) main" >> /etc/apt/sources.list.d/llvm.list && \
      echo "deb-src http://apt.llvm.org/$(lsb_release -cs)/ llvm-toolchain-$(lsb_release -cs) main" >> /etc/apt/sources.list.d/llvm.list && \
      apt-get update; \
    fi

RUN if [ "$(cmake --version | head -n 1 | cut -d ' ' -f 3 | awk '{print $1"\n3.20"}' | sort -Vr | head -n 1)" = "3.20" ]; then \
      wget -O - https://apt.kitware.com/keys/kitware-archive-latest.asc 2>/dev/null | gpg --dearmor - | tee /usr/share/keyrings/kitware-archive-keyring.gpg >/dev/null && \
      echo "deb [signed-by=/usr/share/keyrings/kitware-archive-keyring.gpg] https://apt.kitware.com/ubuntu/ $(lsb_release -cs) main" | tee /etc/apt/sources.list.d/kitware.list >/dev/null && \
      apt-get update; \
    fi

RUN apt-get install -y --only-upgrade clang cmake && apt clean -y

COPY --from=swift /opt/ /opt/

# The AppKit and CoreGraphics Wayland backends (cocotron's WaylandProtocols.cmake).
# A layer of its own, so the compiler layers above stay cached and ccache keeps hitting.
RUN apt-get -y update && apt-get -y install libwayland-dev libxkbcommon-dev wayland-protocols && apt clean -y

COPY --from=rust /opt/rust /opt/rust
ENV PATH=/opt/rust/bin:$PATH

ARG CI_UID=1111
ARG CI_GID=1111
RUN groupadd -g "${CI_GID}" ci || true
RUN useradd -u "${CI_UID}" -g "${CI_GID}" -m ci || true
RUN mkdir -p /ccache
RUN mkdir -p /src/mnt
RUN chown -R ${CI_UID}:${CI_GID} /src
USER ${CI_UID}:${CI_GID}
