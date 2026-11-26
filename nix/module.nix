# NixOS module for Oriel.
# `programs.oriel.enable = true;` installs the launcher and rootless Podman; each user then runs
# `oriel setup` (or double-clicks a .pkg) to create their runtime container.
self:
{ config, lib, pkgs, ... }:

let
  cfg = config.programs.oriel;
in
{
  options.programs.oriel = {
    enable = lib.mkEnableOption "Oriel, which runs macOS applications such as Microsoft Word through Darling";
    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.oriel;
      defaultText = lib.literalExpression "oriel.packages.\${system}.oriel";
      description = "The Oriel launcher package.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    virtualisation.podman.enable = true;
    xdg.mime.enable = true;
  };
}
