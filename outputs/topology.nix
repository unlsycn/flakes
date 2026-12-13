{
  self,
  lib,
  ...
}:
with lib;
{
  flake.mesh-topology =
    let
      meshLib = import ../system/modules/mesh/lib.nix { inherit lib; };
      meshHosts =
        self.nixosConfigurations
        |> filterAttrs (
          _: host:
          host.config.mesh.nebula.enable
          || host.config.mesh.tailnet.enable
          || host.config.mesh.tailnet.server.enable
        );

      publishedNames =
        meshHosts
        |> attrValues
        |> concatMap (
          host:
          host.config.mesh.services
          |> attrValues
          |> filter meshLib.isExposed
          |> map (svc: toLower svc.serviceName)
        );

      duplicatedNames =
        publishedNames |> filter (name: count (other: other == name) publishedNames > 1) |> unique;
      sorted = xs: xs |> unique |> sort lessThan;
    in
    assert assertMsg (duplicatedNames == [ ])
      "Mesh service names must be globally unique across mesh hosts (case-insensitive), duplicated: ${toString duplicatedNames}";
    meshHosts
    |> mapAttrs (
      _: host:
      {
        inherit (host.config.mesh) roles;
        system = host.pkgs.stdenv.hostPlatform.system;

        services =
          host.config.mesh.services
          |> filterAttrs (_: meshLib.isExposed)
          |> mapAttrs' (
            _: svc:
            nameValuePair svc.serviceName {
              inherit (svc) singleDomain publicDomain;
              hosts = meshLib.serviceHosts host.config.mesh svc;
              exposure = { inherit (svc.exposure) nebula tailnet public; };
              http = meshLib.servesHttp svc;
              tcp.ports = sorted svc.tcp.ports;
              udp.ports = sorted svc.udp.ports;
            }
          );

      }
      // optionalAttrs (host.config.mesh.tailnet.enable || host.config.mesh.tailnet.server.enable) {
        tailnet =
          optionalAttrs host.config.mesh.tailnet.enable {
            client = { };
          }
          // optionalAttrs host.config.mesh.tailnet.server.enable {
            server = { };
          };
      }
      // optionalAttrs host.config.mesh.nebula.enable {
        nebula =
          let
            nebulaCfg = host.config.services.nebula.networks.${host.config.mesh.nebula.networkName};
            rotation = host.config.mesh.nebula.portRotation;
          in
          {
            inherit (host.config.mesh.nebula) cidr ip publicEndpoint;
            transport = if host.config.mesh.nebula.mimic.enable then "mimic" else "udp";
            listenPort = nebulaCfg.listen.port;
            sourcePortPool = if rotation.enable then { inherit (rotation.pool) from to; } else null;
          };
      }
    );
}
