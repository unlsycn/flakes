{ config, lib, ... }:
with lib;
{
  options.graphical.enable = mkEnableOption "support for graphical applications";

  config = mkIf config.graphical.enable {
    hardware.graphics.enable = mkDefault true;
    services = {
      pipewire = {
        enable = mkDefault true;
        alsa.enable = mkDefault config.services.pipewire.enable;
        pulse.enable = mkDefault config.services.pipewire.enable;
      };
      libinput.enable = mkDefault true;
    };
  };
}
