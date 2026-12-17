{
  self,
  lib,
  meshLib,
  ...
}:
with lib;
let
  hosts = self.nixosConfigurations;
  checkUnique =
    description: entries:
    let
      duplicates =
        entries |> groupBy (entry: toLower entry.key) |> filterAttrs (_: group: length group > 1);
    in
    assertMsg (duplicates == { }) (
      duplicates
      |> mapAttrsToList (
        key: group: "Duplicate ${description} ${key} on ${concatMapStringsSep ", " (x: x.owner) group}"
      )
      |> concatStringsSep "\n"
    );
in
{
  flake.mesh-topology = {
    nodes =
      let
        nodes =
          hosts
          |> mapAttrs (
            name: host:
            let
              inherit (host.config.mesh) internal tailnet;
              inherit (host.config.services)
                tailscale
                headscale
                coredns
                cryonet
                ;
            in
            optionalAttrs internal.enable {
              internal = {
                inherit (internal) id addresses containerPrefix;
                relay = internal.relay.enable;
                dns = coredns.enable;
              }
              // optionalAttrs internal.lighthouse.enable {
                lighthouse = {
                  host = internal.lighthouse.endpoint;
                  inherit (cryonet) controlPort stunPort;
                };
              };
            }
            // optionalAttrs (tailscale.enable || headscale.enable) {
              tailnet = {
                client = tailscale.enable;
                server = headscale.enable;
                peerRelay = tailscale.peerRelay.enable;
                inherit (tailnet) routedPrefix;
              };
            }
          )
          |> filterAttrs (_: node: node != { });
        prefixes =
          plane: field:
          nodes
          |> filterAttrs (_: node: node.${plane}.${field} or null != null)
          |> mapAttrsToList (
            owner: node: {
              inherit owner;
              key = node.${plane}.${field};
            }
          );
      in
      assert checkUnique "Internal prefix" (prefixes "internal" "containerPrefix");
      assert checkUnique "Tailnet prefix" (prefixes "tailnet" "routedPrefix");
      nodes;

    services =
      let
        published =
          meshLib.instances hosts
          |> concatMap (
            {
              node,
              container,
              config,
            }:
            config.mesh.services
            |> filterAttrs (_: meshLib.isExposed)
            |> mapAttrsToList (
              local: svc: {
                inherit svc node;
                key = svc.serviceName;
                owner = concatStringsSep "/" ([ node ] ++ optional (container != null) container ++ [ local ]);
              }
            )
          );
      in
      assert checkUnique "service name" published;
      published
      |> map (
        {
          svc,
          key,
          node,
          ...
        }:
        nameValuePair key (
          svc.project {
            inherit node;
            inherit (svc) endpoints;
          }
        )
      )
      |> listToAttrs;
  };
}
