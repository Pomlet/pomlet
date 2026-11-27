# Darling's install tree, runnable on the host or in nix/runtime-image.nix.
# `root` is Darling's `cmake --install` tree (`tools/runtime-image BUILD --output DIR --install-only` writes
# DIR/root). Its Linux programs find every library they link or Darling's Mach-O bridges load in Nix.
{ lib, stdenv, fetchurl, autoPatchelfHook
, libglvnd, libGLU, wayland, libxkbcommon, libx11, libxcursor, libxext, libxi, libxrandr, libxkbfile
, ffmpeg_6-headless, cairo, dbus, fontconfig, freetype, giflib, libjpeg8, libpng, libpulseaudio, libtiff
, libxml2_13, openssl, zlib
, root }:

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

  # Libraries Darling's Mach-O bridges load by soname at run time (the elfdep list of tools/runtime-image).
  bridged = [
    ffmpeg_6-headless.lib cairo dbus.lib libglvnd fontconfig.lib freetype libfuse2 giflib libGLU libjpeg8 libpng
    libpulseaudio libtiff.out wayland libx11 libxcursor libxext libxi libxkbcommon libxkbfile libxrandr
  ];
in
stdenv.mkDerivation {
  pname = "oriel-darling";
  version = "0.1.0";
  src = root;
  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib libxml2_13 openssl zlib ];
  runtimeDependencies = bridged;

  # The tree is mostly macOS code: patch only the Linux ELF programs, and keep its shell scripts and debug info.
  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    cp -a usr/local $out
    autoPatchelf $out/bin $out/libexec/darling/bin/mldr $out/libexec/darling/usr/libexec/darling/mldr \
      $out/libexec/darling/Library/Developer/DarlingCLT/usr/bin/ld
    runHook postInstall
  '';

  meta.license = lib.licenses.gpl3Only;
}
