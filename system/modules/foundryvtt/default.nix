{
  config,
  inputs,
  pkgs,
  lib,
  user,
  ...
}:
with lib;
let
  cfg = config.services.foundryvtt;
in
{
  imports = [ inputs.foundryvtt.nixosModules.foundryvtt ];

  options.services.foundryvtt = {
    telemetry = mkOption {
      type = types.bool;
      default = false;
    };
  };

  config = mkIf cfg.enable {
    users.users = mkIf config.host.enable {
      ${user}.extraGroups = [ "foundryvtt" ];
    };

    services.foundryvtt = {
      # https://github.com/nix-foundryvtt/nix-foundryvtt/issues/49
      package =
        (pkgs.callPackage "${inputs.foundryvtt}/pkgs/foundryvtt" { }).overrideAttrs (_: {
          version = "13.0.0+351";
        })
        |> mkDefault;
      hostName = config.mesh.services.fvtt.endpoints.tailnet.host or config.networking.hostName;
      port = 1501;
      minifyStaticFiles = true;
      upnp = false;
      language = "cn.foundry_chn";
      telemetry = false;
    };

    mesh.services.fvtt = {
      exposure = {
        internal = mkDefault true;
        tailnet = mkDefault true;
      };
      http = {
        internalPort = cfg.port;
        locations."/".proxyWebsockets = true;
      };
    };
    services.nginx.clientMaxBodySize = "1024m";

    environment.persistence."/persist".directories = [ cfg.dataDir ];
  };
}
