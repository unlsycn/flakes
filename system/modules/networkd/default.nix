{
  config,
  lib,
  ...
}:
with lib;
{
  config = mkIf (config.host.enable && config.systemd.network.enable) {
    systemd.network = {
      wait-online.enable = !config.networking.networkmanager.enable;

      networks = {
        "99-ethernet-default-dhcp" = {
          matchConfig.Type = "ether";
          matchConfig.Kind = "!*";

          networkConfig.DHCP = "yes";
          networkConfig.IPv6AcceptRA = true;
          linkConfig.RequiredForOnline = false;
        };
      };
    };
  };
}
