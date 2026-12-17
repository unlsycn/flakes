{
  config,
  lib,
  self,
  ...
}:
with lib;
let
  meshLib = import ./lib.nix { inherit lib; };
in
{
  imports = [ ./topology.nix ];

  options.networks =
    let
      string =
        default:
        mkOption {
          type = types.str;
          inherit default;
        };
    in
    {
      containerPrefix = string "10.231.0.0/16";
      internal = {
        name = string "senesperejo";
        domain = string "esper.ejo";
        prefixes.v4 = string "10.122.133.0/24";
        prefixes.v6 = string "fd42:122:133::/48";
      };

      tailnet = {
        domain = string "ts.unlsycn.com";
        controlHost = string "tailnet.unlsycn.com";
        prefixes.v4 = string "100.122.0.0/16";
        prefixes.v6 = string "fd7a:115c:a1e0::/48";
        servicePrefixes.v4 = string "100.100.100.100/32";
        servicePrefixes.v6 = string "fd7a:115c:a1e0::53/128";
        routedPrefix = string "fd42:133:122::/48";
      };
    };

  config = {
    _module.args = { inherit meshLib; };
    flake.nixosModules.mesh._module.args = {
      inherit meshLib;
      inherit (config) networks;
      topology = self.mesh-topology;
    };
  };
}
