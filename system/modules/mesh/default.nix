{
  config,
  lib,
  meshLib,
  ...
}:
with lib;
let
  cfg = config.mesh;
in
{
  imports = [
    ./options.nix
    ./internal.nix
    ./firewall.nix
  ];

  config = {
    mesh.surfaces =
      let
        gateway = config.networking.defaultGateway.interface or null;
        serviceRules =
          plane:
          let
            ports =
              cfg.services
              |> attrValues
              |> filter (svc: svc.exposure.${plane})
              |> map meshLib.servicePorts;
          in
          {
            firewall = {
              allowedTCPPorts = ports |> concatMap (p: p.tcp);
              allowedUDPPorts = ports |> concatMap (p: p.udp);
            };
          };
      in
      {
        physical = mkMerge [
          (mkIf (config.host.enable && gateway != null) { binding.interfaces = mkDefault [ gateway ]; })
          (mkIf config.host.enable (serviceRules "public"))
        ];
        internal = serviceRules "internal";
        tailnet = serviceRules "tailnet";
      };

    assertions =
      cfg.services
      |> mapAttrsToList (
        name: svc:
        let
          exposed = meshLib.isExposed svc;
          http = meshLib.servesHttp svc;
          e = svc.exposure;
        in
        {
          assertion =
            (e.internal -> cfg.surfaces.internal.binding != null)
            && (e.tailnet -> cfg.surfaces.tailnet.binding != null)
            && (e.public && http -> svc.public.domain != null)
            && (svc.singleDomain -> e.internal && e.tailnet && http)
            && (exposed -> http || svc.tcp.ports != [ ] || svc.udp.ports != [ ]);
          message = "Check bindings, domains and published ports for mesh.services.${name}";
        }
      );
  };
}
