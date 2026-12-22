# Libraries Darling's Mach-O bridges load by soname at run time (the elfdep list of tools/runtime-image).
{ stdenv, lib, fetchurl
, libglvnd, libGLU, wayland, libxkbcommon, libx11, libxcursor, libxext, libxi, libxrandr, libxkbfile
, ffmpeg_6-headless, cairo, dbus, fontconfig, freetype, giflib, libjpeg8, libpng, libpulseaudio, libtiff
, vulkan-loader, llvmPackages_21 }:

let
  # Darling's DMG mounter links libfuse 2, which nixpkgs no longer ships; only the library is built.
  libfuse2 = stdenv.mkDerivation rec {
    pname = "libfuse";
    version = "2.9.9";
    src = fetchurl {
      url = "https://github.com/libfuse/libfuse/releases/download/fuse-${version}/fuse-${version}.tar.gz";
      hash = "sha256-0OadXWCMwi/0hDeRrQl/VU3TJUDdyb7XY4zG/qfBtLU=";
    };
    configureFlags = [ "--disable-util" "--disable-example" ];
    meta.license = lib.licenses.lgpl2Only;
  };
in
# Metal opens libvulkan.so.1 and the builder's libLLVM-<major>.so, so the LLVM major follows the builder image.
[
  ffmpeg_6-headless.lib cairo dbus.lib libglvnd fontconfig.lib freetype libfuse2 giflib libGLU libjpeg8.out libpng
  libpulseaudio libtiff.out wayland libx11 libxcursor libxext libxi libxkbcommon libxkbfile libxrandr
  vulkan-loader llvmPackages_21.libllvm.lib
]
