{
  config,
  lib,
  ...
}:
with lib;
{
  config = mkIf config.networking.networkmanager.enable {
    networking.networkmanager = {
      wifi.backend = "iwd";

      unmanaged = mkIf config.systemd.network.enable [
        "*"
        "except:type:wifi"
      ];
    };

    environment.persistence."/persist" = {
      directories = [ "/etc/NetworkManager/system-connections" ];
    };
  };
}
