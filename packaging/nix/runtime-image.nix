# Pomlet runtime image built with Nix.
# The image holds only packaging/nix/darling.nix and what it needs at run time. Build with `just runtime-image-nix`.
{ lib, dockerTools, writeTextDir, makeFontsConf, fontconfig, bashInteractive, coreutils, xdg-user-dirs, dejavu_fonts, mesa
, darling }:

let
  # Present from Darling's separate IPC namespace on X11 (docs/mesa-egl-shm.md).
  mesaPatched =
    assert lib.assertMsg (mesa.version == "26.3.1") "port tools/patches/mesa-*.patch to Mesa ${mesa.version}";
    mesa.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [
        ../../tools/patches/mesa-26.3.1-x11-shm-fallback.patch
        ../../tools/patches/mesa-26.3.1-x11-surface-size.patch
      ];
    });

  # fontconfig's default rules, such as the sans-serif fallback for a family no installed font has; the image has no
  # /etc/fonts/conf.d, the default include.
  fonts = makeFontsConf { fontDirectories = [ dejavu_fonts ]; includes = [ "${fontconfig.out}/etc/fonts/conf.d" ]; };
  passwd = writeTextDir "etc/passwd" "root:x:0:0:root:/root:/bin/sh\nnobody:x:65534:65534:nobody:/nonexistent:/bin/false\n";
  group = writeTextDir "etc/group" "root:x:0:\nnogroup:x:65534:\n";
in
dockerTools.buildLayeredImage {
  name = "localhost/pomlet-runtime";
  tag = "nix";
  contents = [ bashInteractive coreutils xdg-user-dirs ];

  # Darling's paths follow its /usr/local install prefix. /etc stays writable for the machine identity,
  # and graphics drivers sit where nixpkgs' libglvnd and Vulkan loader look for them.
  extraCommands = ''
    mkdir -p usr etc root run tmp
    chmod 1777 tmp
    ln -s ${darling} usr/local
    ln -s ${mesaPatched} run/opengl-driver
    cp ${passwd}/etc/passwd ${group}/etc/group etc/
  '';

  config = {
    Env = [
      "PATH=/usr/local/bin:/bin"
      "FONTCONFIG_FILE=${fonts}"
    ];
  };
}
