{
  config,
  lib,
  networks,
  topology,
  ...
}:
with lib;
let
  inherit (config.services) mihomo;
in
{
  config = mkMerge [
    (mkIf config.mesh.internal.enable {
      services.resolved = {
        enable = true;
        dnsDelegates.internal =
          let
            dns =
              topology.nodes
              |> filterAttrs (_: n: n.internal.dns or false)
              |> attrValues
              |> concatMap (node: attrValues node.internal.addresses);
          in
          mkIf (dns != [ ]) {
            Delegate = {
              DNS = dns;
              Domains = [
                "~${networks.internal.domain}"
              ]
              ++ optional (!config.services.tailscale.enable) "~${networks.tailnet.domain}";
              DefaultRoute = false;
            };
          };
      };
    })
    (mkIf (config.services.resolved.enable && mihomo.enable && mihomo.tunMode) {
      services.mihomo.settings.tun.route-exclude-address = [
        "127.0.0.53/32"
        networks.containerPrefix
      ];
    })
  ];
}
