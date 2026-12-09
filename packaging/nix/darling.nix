# Darling's install tree, runnable on the host or in packaging/nix/runtime-image.nix.
# `root` is Darling's `cmake --install` tree (`tools/runtime-image BUILD --output DIR --install-only` writes
# DIR/root). Its Linux programs find every library they link or Darling's Mach-O bridges load in Nix.
# The tree is split into components (packaging/nix/runtime-layers.json), each its own store path, which `join`
# combines; a framework fix then adds only a new frameworks component.
{ lib, stdenv, fetchurl, autoPatchelfHook
, libglvnd, libGLU, wayland, libxkbcommon, libx11, libxcursor, libxext, libxi, libxrandr, libxkbfile
, ffmpeg_6-headless, cairo, dbus, fontconfig, freetype, giflib, libjpeg8, libpng, libpulseaudio, libtiff
, vulkan-loader, llvmPackages_21
, libxml2, openssl, zlib, python3, runCommand
, root }:

let
  prefix = root + "/usr/local";
  # Strings: filters get them, and interpolating a path would copy the whole tree into the store.
  libexec = toString prefix + "/libexec/darling";
  layers = builtins.fromJSON (builtins.readFile ./runtime-layers.json);

  # Linux programs inside Darling's system root; the host component holds them, patched.
  programs = [ "bin/mldr" "usr/libexec/darling/mldr" "Library/Developer/DarlingCLT/usr/bin/ld" ];

  under = paths: path: lib.any (p: path == "${libexec}/${p}" || lib.hasPrefix "${libexec}/${p}/" path) paths;
  above = paths: path: lib.any (p: lib.hasPrefix "${path}/" "${libexec}/${p}") paths;

  # A part of the system root as it is, without copying it once more.
  component = name: filter: builtins.path { inherit name filter; path = /. + libexec; };
  stable = component "pomlet-darling-stable" (path: type:
    !under programs path && (under layers.stable path || above layers.stable path));
  frameworks = component "pomlet-darling-frameworks" (path: type:
    !under layers.stable path && (under layers.frameworks path || above layers.frameworks path));
  system = component "pomlet-darling-system" (path: type:
    !under (layers.stable ++ layers.frameworks ++ programs) path);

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
  # Metal opens libvulkan.so.1 and the builder's libLLVM-<major>.so, so the LLVM major follows the builder image.
  bridged = [
    ffmpeg_6-headless.lib cairo dbus.lib libglvnd fontconfig.lib freetype libfuse2 giflib libGLU libjpeg8.out libpng
    libpulseaudio libtiff.out wayland libx11 libxcursor libxext libxi libxkbcommon libxkbfile libxrandr
    vulkan-loader llvmPackages_21.libllvm.lib
  ];

  host = stdenv.mkDerivation {
    pname = "pomlet-darling-host";
    version = "0.1.0";
    src = builtins.path {
      name = "pomlet-darling-host-source";
      path = prefix;
      filter = path: type: !lib.hasPrefix "${libexec}/" path || under programs path || above programs path;
    };
    nativeBuildInputs = [ autoPatchelfHook ];
    buildInputs = [ stdenv.cc.cc.lib libxml2 openssl zlib ];
    runtimeDependencies = bridged;

    # Only Linux programs: patch them, and keep their debug info.
    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      cp -a . $out
      autoPatchelf $out/bin ${lib.concatMapStringsSep " " (p: "$out/libexec/darling/${p}") programs}
      runHook postInstall
    '';

    meta.license = lib.licenses.gpl3Only;
  };

  # Joins the host programs with system root components; the first component that has a path wins.
  join = { name ? "pomlet-darling", roots }: runCommand name {
    nativeBuildInputs = [ python3 ];
    passthru = { inherit host roots join; };
    meta.license = lib.licenses.gpl3Only;
  } "python3 ${./join-root.py} $out ${host} ${lib.escapeShellArgs roots}";
in
join { roots = [ frameworks system stable ]; }
