# Oriel's Linux-side launcher and helpers.
# `nix run https://github.com/pomlet/pomlet.git -- setup --pkg PKG`;
# the Darling runtime ships separately as a container image.
{
  description = "Run macOS applications on Linux through the Oriel Darling runtime";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.crane.url = "github:ipetkov/crane";

  outputs = { self, nixpkgs, crane }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      packages = import ./nix { inherit pkgs; craneLib = crane.mkLib pkgs; };
    in
    {
      packages.${system} = {
        inherit (packages) oriel webview auth-session keystore;
        default = packages.oriel;
      };
      nixosModules.default = import ./nix/module.nix self;
      apps.${system}.default = {
        type = "app";
        program = "${packages.oriel}/bin/oriel";
        meta.description = "Oriel launcher";
      };
    };
}
