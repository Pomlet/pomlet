# Oriel's Linux-side packages.
# Build with `nix-build nix -A oriel`, or `nix build` with the root flake; the Darling runtime ships as a container image.
# `--arg runtimeRoot DIR/root` adds a Darling install tree for the host (darling) and its image (runtime-image);
# `--arg macPackages [ PKG ... ]` adds darling-apps, a read-only Darling root with those .pkg files installed;
# oriel-bundle is the launcher with that runtime on its PATH.
{ pkgs ? import <nixpkgs> { }, runtimeRoot ? null, macPackages ? [ ] }:

let
  base = rec {
    webview = pkgs.callPackage ../src/native/webview/package.nix { };
    auth-session = pkgs.callPackage ../src/native/auth-session/package.nix { };
    keystore = pkgs.callPackage ../src/native/keystore/package.nix { };
    oriel = pkgs.callPackage ./oriel.nix { inherit webview auth-session keystore; };
  };
in
base // pkgs.lib.optionalAttrs (runtimeRoot != null) rec {
  darling = pkgs.callPackage ./darling.nix { root = runtimeRoot; };
  runtime-image = pkgs.callPackage ./runtime-image.nix { inherit darling; };
  darling-apps = pkgs.callPackage ./mac-packages.nix { inherit darling; packages = macPackages; };
  # The launcher with its runtime and applications, as one package.
  oriel-bundle = base.oriel.override { darling = if macPackages == [ ] then darling else darling-apps; };
}
