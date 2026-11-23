# Oriel's Linux-side packages.
# Build with `nix-build nix -A oriel`, or `nix build` with the root flake; the Darling runtime ships as a container image.
{ pkgs ? import <nixpkgs> { } }:

rec {
  webview = pkgs.callPackage ../src/native/webview/package.nix { };
  auth-session = pkgs.callPackage ../src/native/auth-session/package.nix { };
  oriel = pkgs.callPackage ./oriel.nix { inherit webview auth-session; };
}
