# Pomlet's Linux-side launcher and helpers.
# `nix run .# -- setup --pkg PKG` from a checkout;
# the Darling runtime ships separately as a container image.
{
  description = "Run macOS applications on Linux through the Pomlet Darling runtime";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.crane.url = "github:ipetkov/crane";

  outputs = { self, nixpkgs, crane }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      packages = import ./packaging/nix { inherit pkgs; craneLib = crane.mkLib pkgs; };
    in
    {
      packages.${system} = {
        inherit (packages) pomlet webview auth-session keystore;
        default = packages.pomlet;
      };
      nixosModules.default = import ./packaging/nix/module.nix self;
      apps.${system}.default = {
        type = "app";
        program = "${packages.pomlet}/bin/pomlet";
        meta.description = "Pomlet launcher";
      };
    };
}
