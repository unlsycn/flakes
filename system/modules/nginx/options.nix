{ lib, ... }:
with lib;
{
  options.mesh.services = mkOption {
    type = types.attrsOf (
      types.submodule {
        options.http = mkOption {
          default = { };
          type = types.submodule (
            { config, ... }: {
              options = {
                internalPort = mkOption {
                  type = types.nullOr types.port;
                  default = null;
                  description = "Local HTTP port to proxy at the root location.";
                };
                internalAddress = mkOption {
                  type = types.str;
                  default = "127.0.0.1";
                };
                locations = mkOption {
                  type = types.attrsOf types.deferredModule;
                  default = { };
                  description = "Location definitions merged into the final nginx virtual host.";
                };
                extraConfig = mkOption {
                  type = types.lines;
                  default = "";
                };
              };

              config.locations."/" = mkIf (config.internalPort != null) {
                proxyPass = mkDefault "http://${config.internalAddress}:${toString config.internalPort}/";
              };
            }
          );
        };
      }
    );
  };
}
