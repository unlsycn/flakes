{
  config,
  lib,
  inputs,
  user,
  ...
}:
with lib;
let
  cfg = config.services.cryonet;
in
{
  imports = [ inputs.cryonet.nixosModules.default ];

  options.services.cryonet = {
    controlPort = mkOption {
      type = types.port;
      default = 2333;
    };
    stunPort = mkOption {
      type = types.port;
      default = 3478;
    };
    udpPorts = mkOption {
      type = types.submodule {
        options.from = mkOption { type = types.port; };
        options.to = mkOption { type = types.port; };
      };
      default = {
        from = 38000;
        to = 38999;
      };
    };
  };

  config = mkIf cfg.enable {
    users.users = mkIf config.host.enable {
      ${user}.extraGroups = [ "cryonet" ];
    };

    services.cryonet.settings.udp-port-range = mkDefault "${toString cfg.udpPorts.from}-${toString cfg.udpPorts.to}";
  };
}
