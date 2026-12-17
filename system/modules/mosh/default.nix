{ config, lib, ... }:
with lib;
let
  cfg = config.programs.mosh;
  portRange = {
    from = 60000;
    to = 61000;
  };
in
{
  config = mkIf cfg.enable {
    programs.mosh.openFirewall = false;

    mesh.surfaces = {
      physical.firewall.allowedUDPPortRanges = mkIf config.host.enable [ portRange ];
      tailscale.firewall.allowedUDPPortRanges = mkIf config.services.tailscale.enable [ portRange ];
      internal.firewall.allowedUDPPortRanges = mkIf (config.mesh.surfaces.internal.binding != null) [
        portRange
      ];
    };
  };
}
