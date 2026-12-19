{
  config,
  lib,
  user,
  ...
}:
with lib;
let
  cfg = config.services.sunshine;
in
{
  config = mkIf cfg.enable {
    users.users = mkIf config.host.enable {
      ${user}.extraGroups = [ "uinput" ];
    };

    services.sunshine = {
      openFirewall = false;
      settings = {
        address_family = "both";
        origin_web_ui_allowed = "pc";
        lan_encryption_mode = 2;
        upnp = "disabled";
      };
      applications.apps = [
        {
          name = "Desktop";
          image-path = "desktop.png";
        }
      ];
    };

    mesh.services.sunshine = {
      serviceName = mkDefault "sunshine-${config.networking.hostName}";
      exposure.tailnet = true;
    }
    // (
      {
        tcp = [
          (-5)
          0
          21
        ];
        udp = [
          9
          10
          11
          13
          21
        ];
      }
      # Sunshine's port family excludes the local-only web UI at base + 1.
      |> mapAttrs (_: offsets: { ports = offsets |> map (offset: cfg.settings.port + offset); })
    );

    environment.persistence."/persist".users = mkIf config.host.enable {
      ${user}.directories = [
        {
          directory = ".config/sunshine";
          mode = "0700";
        }
      ];
    };
  };
}
