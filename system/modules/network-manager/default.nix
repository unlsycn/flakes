{
  config,
  lib,
  user,
  ...
}:
with lib;
{
  imports = [ ./campus.nix ];

  config = mkIf config.networking.networkmanager.enable {
    users.users = mkIf config.host.enable {
      ${user}.extraGroups = [ "networkmanager" ];
    };

    networking.networkmanager = {
      wifi.backend = mkDefault "iwd";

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
