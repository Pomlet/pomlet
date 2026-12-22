# Darling built for Pomlet, to run applications on the host with `pomlet setup --host` instead of
# in a container. The source is the tree that dist/darling/pack.sh packs from a build: prebuilt,
# with its own private libraries and macOS binaries that RPM's ELF post-processing must leave alone.
%global debug_package %{nil}
%global __os_install_post %{nil}
%global _build_id_links none

Name:           pomlet-darling
Version:        0.1.0
Release:        1%{?dist}
Summary:        Darling, the macOS translation layer, as built for Pomlet
License:        GPL-3.0-or-later AND LGPL-2.1-or-later AND IJG AND BSD-3-Clause AND MIT
URL:            https://github.com/pomlet/pomlet
Source0:        pomlet-darling-%{version}-x86_64.tar.zst
ExclusiveArch:  x86_64
AutoReqProv:    no

Requires:       libc.so.6(GLIBC_2.38)(64bit)
Requires:       libgcc_s.so.1()(64bit)
Requires:       libstdc++.so.6()(64bit)
Requires:       libcrypto.so.3()(64bit)
# Darling's bridges load these by name when an application needs them.
Recommends:     cairo dbus-libs fontconfig freetype fuse-overlayfs giflib libglvnd-egl libglvnd-glx
Recommends:     libpng libtiff libwayland-client libwayland-cursor libX11 libXcursor libXext libXi
Recommends:     libxkbcommon libxkbfile libXrandr pulseaudio-libs
Suggests:       fuse-libs llvm21-libs vulkan-loader
Conflicts:      darling

%description
Darling runs macOS programs on Linux. This build lets Pomlet run applications
on the host with `pomlet setup --host` instead of in a container. It carries
its own ffmpeg 8, libjpeg 8 and libxml2 2.15.

%prep
%setup -q

%install
cp -a usr %{buildroot}

%files
%license COPYING
/usr/bin/darling
/usr/bin/darlingserver
/usr/bin/darling-coredump
/usr/bin/darpath
/usr/libexec/darling
/usr/lib/binfmt.d/darling.conf
/usr/share/applications/org.darlinghq.Darling.DiskImageMounter.desktop
/usr/share/icons/hicolor/*/apps/org.darlinghq.Darling.DiskImageMounter.png
/usr/share/mime/packages/org.darlinghq.Darling.DiskImageMounter.xml
