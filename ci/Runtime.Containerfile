# Oriel runtime image.
# The build context is a `cmake --install` tree prepared by `tools/runtime-image`,
# including the Ubuntu packages its native libraries link against. Mesa drivers,
# fonts and xdg-user-dirs are loaded at run time, so they are listed here.
FROM docker.io/library/ubuntu:24.04
COPY oriel-packages.txt /tmp/
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive xargs -a /tmp/oriel-packages.txt apt-get install -y --no-install-recommends \
    libgl1-mesa-dri libegl-mesa0 libglx-mesa0 mesa-vulkan-drivers fonts-dejavu-core xdg-user-dirs \
 && rm -rf /var/lib/apt/lists/* /tmp/oriel-packages.txt
COPY root/ /
