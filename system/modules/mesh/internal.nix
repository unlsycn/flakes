{
  config,
  lib,
  meshLib,
  networks,
  topology,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.mesh.internal;
  cn = config.services.cryonet;
  network = networks.internal;
  host = config.networking.hostName;
  proxy = config.services.mihomo.enable && config.services.mihomo.tunMode;
  lighthouses =
    topology.nodes |> filterAttrs (name: node: name != host && node ? internal.lighthouse);
in
{
  config = mkMerge [
    {
      assertions = [
        {
          assertion =
            (cfg.lighthouse.enable || cfg.relay.enable || cfg.babel.enable) -> cfg.enable && cn.enable;
          message = "Internal lighthouse, relay and Babel require mesh.internal.id and services.cryonet.enable.";
        }
      ];
    }
    (mkIf cfg.enable {
      services.cryonet.enable = mkDefault true;
      mesh.internal.babel.enable = mkDefault cn.enable;
      services.coredns.enable = mkDefault cfg.lighthouse.enable;
      mesh.surfaces.internal.binding = {
        inherit (cfg) addresses;
        interfaces = [ "${cn.settings.interface-prefix}*" ];
      };

      systemd.network = {
        enable = true;
        netdevs."20-${network.name}".netdevConfig = {
          Name = network.name;
          Kind = "dummy";
        };
        networks."20-${network.name}" = {
          matchConfig.Name = network.name;
          address = [
            "${cfg.addresses.v4}/32"
            "${cfg.addresses.v6}/128"
          ];
          linkConfig.RequiredForOnline = false;
          networkConfig = {
            ConfigureWithoutCarrier = true;
            LinkLocalAddressing = false;
            IPv6AcceptRA = false;
          };
          routes =
            (attrValues network.prefixes ++ [ cfg.containerPrefix ]) |> map meshLib.unreachableFallback;
          routingPolicyRules = mkIf (cn.enable && proxy) [
            {
              FirewallMark = cn.settings.fwmark;
              Table = "main";
              Family = "both";
              Priority = 100;
            }
          ];
        };
      };
      networking.firewall.checkReversePath = "loose";
      boot.kernel.sysctl = {
        "net.ipv4.conf.all.rp_filter" = 2;
        "net.ipv4.conf.default.rp_filter" = 2;
      };
    })
    (mkIf (cfg.enable && cn.enable) {
      services.cryonet.settings =
        let
          directory = ../../hosts/${pkgs.stdenv.hostPlatform.system}/${host}/_generated;
          targets = format: lighthouses |> mapAttrsToList (name: n: format name n.internal.lighthouse);
        in
        {
          ca = ../cryonet/_generated/ca.crt;
          cert = directory + "/cryonet.crt";
          key = config.sops.secrets.cryonet-key.path;
          network-id = network.name;
          network-cidr = attrValues network.prefixes;
          interface-prefix = mkDefault "sejo";
          servers = targets (
            name: lighthouse: "${name}@ws://${lighthouse.host}:${toString lighthouse.controlPort}"
          );
          stun-servers = targets (_: lighthouse: "stun:${lighthouse.host}:${toString lighthouse.stunPort}");
          listen = mkIf cfg.lighthouse.enable "0.0.0.0:${toString cn.controlPort}";
          stun-listen = mkIf cfg.lighthouse.enable [ "0.0.0.0:${toString cn.stunPort}" ];
          fwmark = mkIf proxy (mkDefault 4242);
        };
      sops.secrets.cryonet-key = {
        sopsFile = ../../hosts/${pkgs.stdenv.hostPlatform.system}/${host}/_generated/cryonet.key;
        format = "binary";
        owner = "cryonet";
        reloadUnits = [ "cryonet.service" ];
      };
      mesh.surfaces.physical.firewall = {
        allowedTCPPorts = optional cfg.lighthouse.enable cn.controlPort;
        allowedUDPPorts = optional cfg.lighthouse.enable cn.stunPort;
      };
      # Keep the cgroup stable across daemon restarts and nftables reloads.
      systemd.slices.cryonet.description = "Cryonet transport sockets";
      systemd.services.cryonet.serviceConfig.Slice = "cryonet.slice";
      systemd.services.nftables = {
        requires = [ "cryonet.slice" ];
        after = [ "cryonet.slice" ];
      };
      services.mihomo.settings = mkIf proxy {
        dns.fake-ip-filter = [
          "+.${network.domain}"
        ]
        ++ (lighthouses |> mapAttrsToList (_: node: node.internal.lighthouse.host));
        tun.route-exclude-address = attrValues network.prefixes;
      };
    })
  ];
}
