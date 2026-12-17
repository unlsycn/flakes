{
  config,
  lib,
  meshLib,
  networks,
  ...
}:
with lib;
{
  config = mkIf config.services.samba.enable {
    services.samba = {
      nmbd.enable = false;
      settings = {
        global = {
          workgroup = "WORKGROUP";
          security = "user";
          "hosts allow" =
            (
              meshLib.prefixes networks "tailnet"
              ++ [
                "127.0.0.1"
                "::1"
                "localhost"
              ]
            )
            |> concatStringsSep " ";
          "guest account" = "nobody";
          "map to guest" = "never";
          "smb ports" = config.mesh.services.samba.tcp.ports;
        };

        FoundryVTT =
          let
            fvtt = config.services.foundryvtt;
          in
          mkIf fvtt.enable {
            comment = "FoundryVTT Data (Tailnet Only)";
            path = "${fvtt.dataDir}/Data";
            browseable = "yes";
            "read only" = "no";
            "guest ok" = "no";
            "force user" = "foundryvtt";
            "force group" = "foundryvtt";
            "create mask" = "0664";
            "directory mask" = "0775";
            "valid users" = "@foundryvtt";
          };
      };
    };

    environment.persistence."/persist".directories = [ "/var/lib/samba" ];

    mesh.services.samba = {
      serviceName = "smb";
      exposure.tailnet = mkDefault true;
      tcp.ports = [ 445 ];
    };
  };
}
