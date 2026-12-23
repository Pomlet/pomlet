# Pomlet's launcher and helpers, with the released Darling (pomlet-host, the default) or without (pomlet).
# `nix profile install github:pomlet/pomlet`, then `pomlet install App.pkg`.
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
        inherit (packages) pomlet pomlet-host darling-release webview auth-session keystore;
        default = packages.pomlet-host;
      };
      nixosModules.default = import ./packaging/nix/module.nix self;
      # Node.js for the website (website/site), used by `just site`.
      devShells.${system}.site = pkgs.mkShell { packages = [ pkgs.nodejs_22 ]; };
      apps.${system}.default = {
        type = "app";
        program = "${packages.pomlet-host}/bin/pomlet";
        meta.description = "Pomlet launcher";
      };
    };
}
