# Oriel's Linux-side launcher and helpers.
# `nix run https://github.com/pomlet/pomlet.git -- setup --pkg PKG`;
# the Darling runtime ships separately as a container image.
{
  description = "Run Microsoft Word for Mac on Linux through the Oriel Darling runtime";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      packages = import ./nix { pkgs = nixpkgs.legacyPackages.${system}; };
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
