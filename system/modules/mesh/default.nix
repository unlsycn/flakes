{
  config,
  options,
  lib,
  ...
}:
with lib;
let
  cfg = config.mesh;
  meshLib = import ./lib.nix { inherit lib; };
in
{
  imports = [
    ./options.nix
  ];

  config = mkMerge [
    {
      mesh.surfaces = mkMerge (
        [
          {
            public.interfaces =
              let
                gatewayInterface = config.networking.defaultGateway.interface or null;
              in
              mkDefault (optional (gatewayInterface != null) gatewayInterface);
          }
          (mkIf cfg.nebula.enable {
            nebula.interfaces = mkDefault [
              config.services.nebula.networks.${cfg.nebula.networkName}.tun.device
            ];
          })
          (mkIf cfg.tailnet.enable {
            tailnet.interfaces = mkDefault [ "tailscale0" ];
          })
        ]
        ++ (
          meshLib.networks
          |> map (network: {
            ${network} =
              let
                exposed = cfg.services |> attrValues |> filter (svc: svc.exposure.${network});
              in
              {
                allowedTCPPorts = exposed |> concatMap (svc: svc.tcp.ports);
                allowedUDPPorts = exposed |> concatMap (svc: svc.udp.ports);
              };
          })
        )
      );

      assertions =
        (
          cfg.services
          |> mapAttrsToList (
            name: svc: {
              assertion = svc.exposure.nebula -> cfg.nebula.enable;
              message = "mesh.services.${name}.exposure.nebula requires mesh.id on this host";
            }
          )
        )
        ++ (
          cfg.services
          |> mapAttrsToList (
            name: svc: {
              assertion = svc.exposure.tailnet -> cfg.tailnet.enable;
              message = "mesh.services.${name}.exposure.tailnet requires mesh.tailnet.enable on this host";
            }
          )
        )
        ++ (
          cfg.services
          |> mapAttrsToList (
            name: svc: {
              assertion = !svc.singleDomain || (svc.exposure.nebula && svc.exposure.tailnet);
              message = "mesh.services.${name}.singleDomain requires both Nebula and Tailnet exposure";
            }
          )
        )
        ++ (
          cfg.services
          |> mapAttrsToList (
            name: svc: {
              assertion = !(svc.exposure.public && meshLib.servesHttp svc) || svc.publicDomain != null;
              message = "mesh.services.${name}.exposure.public requires publicDomain when publishing HTTP";
            }
          )
        )
        ++ (
          cfg.services
          |> mapAttrsToList (
            name: svc: {
              assertion = meshLib.isExposed svc -> (meshLib.servesHttp svc || meshLib.hasRawPorts svc);
              message = "mesh.services.${name} is exposed but defines neither HTTP (http.internalPort or http.locations) nor raw ports (tcp.ports / udp.ports)";
            }
          )
        )
        ++ [
          {
            assertion =
              let
                publishedNames =
                  cfg.services
                  |> attrValues
                  |> filter meshLib.isExposed
                  |> map (svc: toLower svc.serviceName);
              in
              length publishedNames == length (unique publishedNames);
            message = "mesh service names must be unique on each host (case-insensitive)";
          }
          {
            assertion = cfg.tailnet.enable -> config.networking.firewall.enable;
            message = "mesh.tailnet.enable = true requires networking.firewall.enable = true";
          }
        ];
    }

    (mkIf config.networking.firewall.enable {
      networking.firewall =
        let
          interfaceSurfaces = cfg.surfaces |> attrValues |> filter (s: s.interfaces != [ ]);
          sortPorts = ports: ports |> unique |> sort lessThan;
          sortRanges =
            ranges: ranges |> unique |> sort (a: b: a.from < b.from || (a.from == b.from && a.to < b.to));
          mergeSurfaceRules =
            surfaces:
            {
              allowedTCPPorts = sortPorts;
              allowedUDPPorts = sortPorts;
              allowedTCPPortRanges = sortRanges;
              allowedUDPPortRanges = sortRanges;
            }
            |> mapAttrs (name: sortRule: surfaces |> concatMap (s: s.${name}) |> sortRule);
        in
        {
          interfaces =
            interfaceSurfaces
            |> concatMap (
              s:
              s.interfaces
              |> map (interface: {
                inherit interface;
                surface = s;
              })
            )
            |> groupBy (binding: binding.interface)
            |> mapAttrs (_: bindings: bindings |> map (binding: binding.surface) |> mergeSurfaceRules);

          trustedInterfaces =
            interfaceSurfaces
            |> filter (s: s.trusted)
            |> concatMap (s: s.interfaces)
            |> unique;

          inherit
            (mergeSurfaceRules (
              optional (cfg.surfaces ? public && cfg.surfaces.public.interfaces == [ ]) cfg.surfaces.public
            ))
            allowedTCPPorts
            allowedUDPPorts
            allowedTCPPortRanges
            allowedUDPPortRanges
            ;

          extraInputRules =
            interfaceSurfaces
            |> concatMap (
              s:
              s.allowedTCPPortsFrom
              |> map (
                rule:
                "iifname { ${s.interfaces |> map (i: ''"${i}"'') |> concatStringsSep ", "} } ip saddr { ${
                  rule.sources
                  |> unique
                  |> sort lessThan
                  |> concatStringsSep ", "
                } } tcp dport ${toString rule.port} accept"
              )
            )
            |> unique
            |> sort lessThan
            |> concatStringsSep "\n";
        };

      assertions =
        let
          missingInterfaceSurfaces =
            cfg.surfaces
            |> mapAttrsToList (name: surface: { inherit name surface; })
            |> filter (
              entry:
              (
                entry.surface.trusted
                || entry.surface.allowedTCPPorts != [ ]
                || entry.surface.allowedUDPPorts != [ ]
                || entry.surface.allowedTCPPortRanges != [ ]
                || entry.surface.allowedUDPPortRanges != [ ]
                || entry.surface.allowedTCPPortsFrom != [ ]
              )
              && entry.surface.interfaces == [ ]
              && (entry.name != "public" || entry.surface.trusted)
            )
            |> map (entry: "mesh.surfaces.${entry.name}");

          offendingDefs =
            [
              "allowedTCPPorts"
              "allowedUDPPorts"
              "allowedTCPPortRanges"
              "allowedUDPPortRanges"
            ]
            |> concatMap (
              name:
              options.networking.firewall.${name}.definitionsWithLocations
              |> filter (
                d:
                let
                  source = d.file |> toString;
                in
                d.value != [ ] && source != toString ./.
              )
              |> map (d: "networking.firewall.${name} <- ${toString d.file}")
            );
        in
        [
          {
            assertion = missingInterfaceSurfaces == [ ];
            message = ''
              Mesh surfaces with trusted access or non-public rules must declare an interface.
              Missing interfaces:
              ${concatStringsSep "\n" missingInterfaceSurfaces}
            '';
          }
          {
            assertion = offendingDefs == [ ];
            message = ''
              A module wrote a global networking.firewall.allowed* list, which the mesh surface model forbids.
              Declare the intended surface via mesh.surfaces.<public|nebula|tailnet>.* instead.
              Offending definitions:
              ${concatStringsSep "\n" offendingDefs}
            '';
          }
        ];
    })
  ];
}
