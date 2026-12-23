# NixOS module for Pomlet.
# `programs.pomlet.enable = true;` installs the launcher and rootless Podman; each user then runs
# `pomlet setup --container` (or double-clicks a .pkg) to create their runtime container. With
# `runtime = "host"` it installs `darlingPackage` instead, which `pomlet install` uses without setup.
self:
{ config, lib, pkgs, ... }:

let
  cfg = config.programs.pomlet;
in
{
  options.programs.pomlet = {
    enable = lib.mkEnableOption "Pomlet, which runs macOS applications through Darling";
    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.pomlet;
      defaultText = lib.literalExpression "pomlet.packages.\${system}.pomlet";
      description = "The Pomlet launcher package.";
    };
    runtime = lib.mkOption {
      type = lib.types.enum [ "container" "host" ];
      default = "container";
      description = "Run Darling in a rootless Podman container, or rootless on the host from `darlingPackage`.";
    };
    darlingPackage = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      example = lib.literalExpression ''pkgs.callPackage "''${pomlet}/packaging/nix/darling.nix" { root = ./runtime-nix/root; }'';
      description = "The host runtime's Darling, built from a Darling install tree as `just darling-nix` does.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = cfg.runtime == "host" -> cfg.darlingPackage != null;
      message = "programs.pomlet.runtime = \"host\" needs programs.pomlet.darlingPackage.";
    }];
    environment.systemPackages = [ cfg.package ] ++ lib.optional (cfg.runtime == "host" && cfg.darlingPackage != null) cfg.darlingPackage;
    virtualisation.podman.enable = cfg.runtime == "container";
    xdg.mime.enable = true;
  };
}
