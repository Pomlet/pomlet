# Pomlet runtime image.
# The build context is a `cmake --install` tree prepared by `tools/runtime-image`,
# including the Ubuntu packages its native libraries link against. Mesa drivers,
# fonts, xdg-user-dirs and the Wayland backend's libraries are loaded at run time,
# so they are listed here.
FROM docker.io/library/ubuntu:26.04 AS base
# Every apt call installs from this Ubuntu snapshot, so the Gallium library stays
# the one tools/build-mesa-egl-compat pins. Bump both together.
ARG UBUNTU_SNAPSHOT=20261202T120000Z
COPY pomlet-packages.txt /tmp/
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ca-certificates \
 && printf 'APT::Snapshot "%s";\n' "$UBUNTU_SNAPSHOT" > /etc/apt/apt.conf.d/50pomlet-snapshot \
 && apt-get update \
 && DEBIAN_FRONTEND=noninteractive xargs -a /tmp/pomlet-packages.txt apt-get install -y --no-install-recommends \
    libgl1-mesa-dri libegl-mesa0 libglx-mesa0 mesa-vulkan-drivers fonts-dejavu-core xdg-user-dirs \
    libwayland-client0 libwayland-cursor0 libwayland-egl1 libxkbcommon0 \
 && rm -rf /var/lib/apt/lists/* /tmp/pomlet-packages.txt

# Mesa's X11 and Wayland EGL frontend, patched to present from Darling's separate IPC
# namespace (docs/mesa-egl-shm.md). It links the base layer's Gallium, so both match.
FROM base AS mesa-egl
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    build-essential pkg-config ninja-build python3-pip python3-mako python3-packaging python3-yaml \
    flex bison curl ca-certificates patch xz-utils binutils \
    libdrm-dev libglvnd-dev libexpat1-dev zlib1g-dev libzstd-dev libx11-dev libx11-xcb-dev libxext-dev \
    libxfixes-dev libxrandr-dev libxshmfence-dev libxxf86vm-dev libxcb1-dev libxcb-dri2-0-dev \
    libxcb-dri3-dev libxcb-glx0-dev libxcb-present-dev libxcb-randr0-dev libxcb-shm0-dev libxcb-sync-dev \
    libxcb-xfixes0-dev libwayland-dev libwayland-egl-backend-dev wayland-protocols \
 && pip3 install --break-system-packages --no-cache-dir meson==1.5.2
COPY mesa/ /src/
RUN --mount=type=cache,target=/var/cache/pomlet-mesa \
    POMLET_MESA_SOURCE_CACHE=/var/cache/pomlet-mesa /src/tools/build-mesa-egl-compat /out

FROM base
COPY --from=mesa-egl /out/libEGL_mesa.so.0 /usr/lib/pomlet/libEGL_mesa.so.0
RUN dpkg-divert --quiet --rename --divert /usr/share/glvnd/egl_vendor.d/50_mesa.json.ubuntu \
    --add /usr/share/glvnd/egl_vendor.d/50_mesa.json \
 && printf '{"file_format_version": "1.0.0", "ICD": {"library_path": "/usr/lib/pomlet/libEGL_mesa.so.0"}}\n' \
    > /usr/share/glvnd/egl_vendor.d/50_pomlet_mesa.json
COPY layers/stable/ /
COPY layers/system/ /
COPY layers/frameworks/ /
