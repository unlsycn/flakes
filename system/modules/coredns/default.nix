{
  config,
  lib,
  networks,
  pkgs,
  topology,
  ...
}:
with lib;
let
  local = config.mesh.internal;
in
{
  config = mkIf (local.enable && config.services.coredns.enable) {
    services.coredns.config =
      let
        nodes = topology.nodes |> filterAttrs (_: n: n ? internal);
        published = topology.services |> attrValues |> filter (svc: svc.endpoints ? internal);
        records =
          host: addresses:
          addresses |> map (addr: "${host}. IN ${if hasInfix ":" addr then "AAAA" else "A"} ${addr}");
        zone =
          domain: lines:
          let
            nameservers =
              nodes
              |> filterAttrs (_: n: n.internal.dns)
              |> attrNames
              |> map (name: "${name}.${networks.internal.domain}.");
            file = pkgs.writeText "${domain}.zone" ''
              $ORIGIN ${domain}.
              $TTL 300
              @ IN SOA ${head nameservers} admin.unlsycn.com. ( 1 3600 600 86400 60 )
              ${nameservers |> map (ns: "@ IN NS ${ns}") |> concatStringsSep "\n"}
              ${lines |> concatStringsSep "\n"}
            '';
          in
          ''
            ${domain} {
              bind ${local.addresses.v4} ${local.addresses.v6}
              file ${file}
              errors
            }
          '';

        machines =
          nodes
          |> mapAttrsToList (
            name: n: records "${name}.${networks.internal.domain}" (attrValues n.internal.addresses)
          )
          |> concatLists;
        services =
          published |> concatMap (s: records s.endpoints.internal.host s.endpoints.internal.target.addresses);
        aliases =
          published
          |> filter (s: s.singleDomain or false)
          |> concatMap (s: records s.endpoints.tailnet.host s.endpoints.internal.target.addresses);
      in
      zone networks.internal.domain (machines ++ services) + zone networks.tailnet.domain aliases;

    systemd.services.coredns = {
      after = [ "systemd-networkd.service" ];
      serviceConfig.Restart = "on-failure";
    };
    mesh.surfaces.internal.firewall = {
      allowedTCPPorts = [ 53 ];
      allowedUDPPorts = [ 53 ];
    };
  };
}
