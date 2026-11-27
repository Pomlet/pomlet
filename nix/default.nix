# Oriel's Linux-side packages.
# Build with `nix-build nix -A oriel`, or `nix build` with the root flake; the Darling runtime ships as a container image.
# `--arg runtimeRoot DIR/root` adds a Darling install tree for the host (darling) and its image (runtime-image).
{ pkgs ? import <nixpkgs> { }, runtimeRoot ? null }:

rec {
  webview = pkgs.callPackage ../src/native/webview/package.nix { };
  auth-session = pkgs.callPackage ../src/native/auth-session/package.nix { };
  keystore = pkgs.callPackage ../src/native/keystore/package.nix { };
  oriel = pkgs.callPackage ./oriel.nix { inherit webview auth-session keystore; };
} // pkgs.lib.optionalAttrs (runtimeRoot != null) rec {
  darling = pkgs.callPackage ./darling.nix { root = runtimeRoot; };
  runtime-image = pkgs.callPackage ./runtime-image.nix { inherit darling; };
}
