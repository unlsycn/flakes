{ config, lib, ... }:
with lib;
{
  options.desktop.enable = mkEnableOption "desktop workstation environment";

  config = mkIf config.desktop.enable {
    graphical.enable = true;
    programs.hyprland.enable = mkDefault true;

    services = {
      sunshine.enable = mkDefault true;
      printing.enable = mkDefault true;
      blueman.enable = mkDefault true;
    };
  };
}
