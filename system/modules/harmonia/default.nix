{
  config,
  lib,
  inputs,
  ...
}:
with lib;
let
  cfg = config.services.harmonia-dev;
in
{
  imports = [ inputs.harmonia.nixosModules.harmonia ];
  options.services.harmonia-dev = {
    port = mkOption {
      type = types.port;
      default = 5000;
    };
  };
  config = mkIf cfg.cache.enable {
    services.harmonia-dev.cache.settings = {
      bind = "${if config.services.nginx.enable then "127.0.0.1" else "[::]"}:${cfg.port |> toString}";
      enable_compression = true;
    };

    mesh.services.cache = {
      project =
        base:
        base // { publicKeys = [ "cache.unlsycn.com-1:beAofQCYfkbHnku0lL7kKzAc1ZCMA4NC3GWqcp5lsio=" ]; };
      http = {
        internalPort = cfg.port;
        internalAddress = "127.0.0.1";
      };
      exposure = {
        internal = true;
      };
    };

  };
}
