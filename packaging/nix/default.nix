# Pomlet's Linux-side packages.
# Build with `nix-build nix -A pomlet`, or `nix build` with the root flake; the Darling runtime ships as a container image.
# `--arg runtimeRoot DIR/root` adds a Darling install tree for the host (darling) and its image (runtime-image);
# `--arg macPackages [ PKG ... ]` adds app-layer, what installing those .pkg files writes (`just app-layer`
# adds it to the store as a plain path); `--arg appLayers [ PATH ... ]` adds such paths to pomlet-bundle,
# the launcher with Darling's components and those layers joined into its runtime.
# Crane, which builds the launcher's crates apart from it, comes from the flake's lock unless given.
{ pkgs ? import <nixpkgs> { }
, craneLib ? import (builtins.fetchTree (builtins.fromJSON (builtins.readFile ../../flake.lock)).nodes.crane.locked) { inherit pkgs; }
, runtimeRoot ? null, macPackages ? [ ], appLayers ? [ ] }:

let
  base = rec {
    webview = pkgs.callPackage ../../src/native/webview/package.nix { };
    auth-session = pkgs.callPackage ../../src/native/auth-session/package.nix { };
    keystore = pkgs.callPackage ../../src/native/keystore/package.nix { };
    pomlet = pkgs.callPackage ./pomlet.nix { inherit craneLib webview auth-session keystore; };
  };
in
base // pkgs.lib.optionalAttrs (runtimeRoot != null) rec {
  darling = pkgs.callPackage ./darling.nix { root = runtimeRoot; };
  runtime-image = pkgs.callPackage ./runtime-image.nix { inherit darling; };
  app-layer = pkgs.callPackage ./mac-packages.nix { inherit darling; packages = macPackages; };
  # The launcher with its runtime and applications; app layers win over Darling's own files.
  pomlet-bundle = base.pomlet.override { darling = darling.join { roots = appLayers ++ darling.roots; }; };
}
