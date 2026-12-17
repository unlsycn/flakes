{
  config,
  lib,
  networks,
  meshLib,
  ...
}:
with lib;
let
  mesh = config.mesh;
  read =
    type: default:
    mkOption {
      inherit type default;
      readOnly = true;
    };
  list =
    element:
    mkOption {
      type = types.listOf element;
      default = [ ];
    };
in
{
  options.mesh = {
    internal =
      let
        inherit (mesh) internal;
      in
      {
        id = mkOption {
          type = types.nullOr (types.ints.between 1 254);
          default = null;
        };
        enable = read types.bool (internal.id != null);
        containerPrefix = read (types.nullOr types.str) (
          if internal.enable then meshLib.internalPrefix networks internal.id else null
        );
        addresses = read (types.attrsOf types.str) (
          optionalAttrs internal.enable {
            v4 = "${removeSuffix ".0/24" networks.internal.prefixes.v4}.${toString internal.id}";
            v6 = meshLib.hostAddress internal.containerPrefix;
          }
        );
        lighthouse = {
          endpoint = mkOption {
            type = types.nullOr types.nonEmptyStr;
            default = null;
          };
          enable = read types.bool (internal.lighthouse.endpoint != null);
        };
        relay.enable = mkEnableOption "the Internal relay";
        babel.enable = mkEnableOption "Internal routing via Babel";
      };

    tailnet.routedPrefix = read (types.nullOr types.str) (
      if config.services.tailscale.enable then
        meshLib.tailnetPrefix networks config.networking.hostName
      else
        null
    );

    surfaces = mkOption {
      default = { };
      type = types.attrsOf (
        types.submodule {
          options = {
            binding = mkOption {
              default = null;
              type = types.nullOr (
                types.submodule {
                  options = {
                    interfaces = list types.str;
                    addresses = mkOption {
                      type = types.attrsOf types.str;
                      default = { };
                    };
                  };
                }
              );
            };
            firewall =
              let
                portRange = types.submodule {
                  options = {
                    from = mkOption { type = types.port; };
                    to = mkOption { type = types.port; };
                  };
                };
                portFrom = types.submodule {
                  options = {
                    port = mkOption { type = types.port; };
                    sources = list types.str;
                  };
                };
              in
              {
                allowedTCPPorts = list types.port;
                allowedUDPPorts = list types.port;
                allowedTCPPortRanges = list portRange;
                allowedUDPPortRanges = list portRange;
                allowedTCPPortsFrom = list portFrom;
                allowedUDPPortsFrom = list portFrom;
              };
          };
        }
      );
    };

    services = mkOption {
      default = { };
      type = types.attrsOf (
        types.submodule (
          { name, config, ... }: {
            options = {
              serviceName = mkOption {
                type = types.strMatching "[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?";
                default = name;
              };
              exposure = genAttrs meshLib.planes (plane: mkEnableOption "publication on ${plane}");
              public.domain = mkOption {
                type = types.nullOr types.str;
                default = null;
              };
              singleDomain = mkEnableOption "a canonical Tailnet URL with an Internal redirect";
              tcp.ports = list types.port;
              udp.ports = list types.port;
              endpoints = read (types.attrsOf types.raw) (meshLib.endpoints networks mesh.surfaces config);
              project = mkOption {
                type = types.functionTo types.raw;
                default = id;
              };
            };
          }
        )
      );
    };
  };
}
