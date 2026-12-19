{
  config,
  lib,
  managedContainers,
  meshLib,
  networks,
  ...
}:
with lib;
let
  cfg = config.services.tailscale;
  tailnet = networks.tailnet;
  prefix = config.mesh.tailnet.routedPrefix;
  address = meshLib.hostAddress prefix;
  udpPorts = [ cfg.port ] ++ optional cfg.peerRelay.enable cfg.peerRelay.port;
in
{
  options.services.tailscale.peerRelay = {
    enable = mkEnableOption "Tailscale Peer Relay";
    port = mkOption {
      type = types.port;
      default = 24242;
    };
  };

  config = mkIf cfg.enable {
    services.tailscale = {
      openFirewall = false;
      useRoutingFeatures = mkDefault "client";
      relayServerPort = if cfg.peerRelay.enable then cfg.peerRelay.port else "";
      extraSetFlags =
        let
          announce =
            any (svc: svc.exposure.tailnet) (attrValues config.mesh.services)
            || any (guest: guest.privateNetwork) (attrValues managedContainers);
        in
        [
          "--netfilter-mode=off"
          "--accept-dns=true"
          "--accept-routes=true"
          "--advertise-routes=${optionalString announce prefix}"
        ];
    };
    systemd.services.tailscaled-set.serviceConfig.RemainAfterExit = true;
    systemd.network.networks."10-tailnet-services" = {
      matchConfig.Name = "lo";
      address = [ "${address}/128" ];
      networkConfig = {
        KeepConfiguration = true;
        LinkLocalAddressing = false;
        IPv6AcceptRA = false;
      };
      routes = [ (meshLib.unreachableFallback prefix) ];
      linkConfig.RequiredForOnline = false;
    };

    mesh.surfaces = {
      # Device access uses Headscale addresses. Service access uses the routed /128.
      tailscale.binding = {
        interfaces = [ cfg.interfaceName ];
        addresses = tailnet.prefixes;
      };
      tailnet.binding = {
        interfaces = [ cfg.interfaceName ];
        addresses.v6 = address;
      };
      physical.firewall.allowedUDPPorts = udpPorts;
    };

    assertions = [
      {
        assertion = cfg.peerRelay.enable -> cfg.peerRelay.port != cfg.port;
        message = "Tailscale Peer Relay and tailscaled need distinct UDP ports.";
      }
    ];

    services.mihomo = mkIf config.services.mihomo.enable (
      let
        excluded = meshLib.prefixes networks "tailnet" ++ attrValues tailnet.servicePrefixes;
      in
      {
        settings = mkIf config.services.mihomo.tunMode {
          dns.fake-ip-filter = [
            "+.${tailnet.domain}"
            tailnet.controlHost
            "+.tailscale.com"
          ];
          tun = {
            route-exclude-address = excluded;
            exclude-src-port = udpPorts;
            exclude-dst-port = [
              cfg.port
              cfg.peerRelay.port
            ];
          };
        };
        routes.Tailnet = {
          rules = [
            {
              type = "DOMAIN";
              rule = tailnet.controlHost;
              priority = 100;
            }
          ]
          ++ (
            excluded
            |> map (rule: {
              type = if hasInfix ":" rule then "IP-CIDR6" else "IP-CIDR";
              inherit rule;
              params = [ "no-resolve" ];
              priority = 100;
            })
          )
          ++ (
            udpPorts
            |> concatMap (
              port:
              [
                "SRC"
                "DST"
              ]
              |> map (side: {
                type = "AND";
                rule = "((NETWORK,UDP),(${side}-PORT,${toString port}))";
                priority = 100;
              })
            )
          );
          proxies = [ "DIRECT" ];
          default = "DIRECT";
        };
      }
    );
  };
}
