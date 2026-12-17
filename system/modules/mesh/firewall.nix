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
  cfg = config.mesh;
  inherit (cfg) surfaces internal;
  guests = managedContainers |> filterAttrs (_: c: c.privateNetwork);
  relay = internal.relay.enable;
  forwarding = guests != { } || relay;
  sockets = internal.enable && config.services.cryonet.enable;
  tun = "${config.services.cryonet.settings.interface-prefix}*";
  quoted = names: names |> map builtins.toJSON |> concatStringsSep ", ";
  lines = concatStringsSep "\n";
  family = ip: if hasInfix ":" ip then "ip6" else "ip";

  # Host services also accept connections from their own containers on that plane.
  ingress =
    plane:
    surfaces.${plane}.binding.interfaces
    ++ (
      guests
      |> filterAttrs (_: c: (c.config.mesh.surfaces.${plane}.binding or null) != null)
      |> attrNames
      |> map (name: "ve-${name}")
    );
in
{
  config = mkIf (config.host.enable || config.boot.isNspawnContainer) {
    assertions =
      (
        surfaces
        |> mapAttrsToList (
          name: surface: {
            assertion =
              (surface.firewall |> attrValues |> any (values: values != [ ]))
              -> (surface.binding.interfaces or [ ]) != [ ];
            message = "mesh.surfaces.${name} has inbound rules but no interface binding";
          }
        )
      )
      ++ (
        [
          "allowedTCPPorts"
          "allowedUDPPorts"
          "allowedTCPPortRanges"
          "allowedUDPPortRanges"
        ]
        |> map (key: {
          assertion = config.networking.firewall.${key} == [ ];
          message = "Declare ${key} on a mesh surface instead of all interfaces.";
        })
      );

    boot.kernel.sysctl = mkIf forwarding {
      "net.ipv4.ip_forward" = 1;
      "net.ipv6.conf.all.forwarding" = 1;
      "net.ipv6.conf.default.accept_ra" = 2;
    };

    # The build sandbox has no live systemd slice to look up.
    networking.nftables.preCheckRuleset = mkIf sockets ''
      sed -i '/socket cgroupv2 level 1 "cryonet.slice"/d' ruleset.conf
    '';

    networking.firewall =
      let
        interfaces = names: "iifname { ${quoted names} }";
        render =
          devices: destination: rules:
          let
            match =
              devices + optionalString (destination != null) " ${family destination} daddr ${destination}";
            ports =
              proto: numbers: ranges:
              let
                values = (map toString numbers ++ map (r: "${toString r.from}-${toString r.to}") ranges) |> unique;
              in
              optionalString (values != [ ]) "${match} ${proto} dport { ${concatStringsSep ", " values} } accept";
            portsFrom =
              proto: entries:
              entries
              |> concatMap (
                { port, sources }:
                sources
                |> filter (ip: destination == null || family ip == family destination)
                |> map (ip: "${match} ${family ip} saddr ${ip} ${proto} dport ${toString port} accept")
              );
          in
          lines (
            [
              (ports "tcp" rules.allowedTCPPorts rules.allowedTCPPortRanges)
              (ports "udp" rules.allowedUDPPorts rules.allowedUDPPortRanges)
            ]
            ++ portsFrom "tcp" rules.allowedTCPPortsFrom
            ++ portsFrom "udp" rules.allowedUDPPortsFrom
          );
      in
      {
        filterForward = mkIf config.host.enable true;
        extraInputRules = mkIf config.networking.nftables.enable (
          (
            surfaces
            |> mapAttrsToList (
              plane: surface:
              let
                inherit (surface) binding firewall;
                match = interfaces (ingress plane);
              in
              optionalString (binding != null) (
                if plane == "physical" then
                  render (interfaces binding.interfaces) null firewall
                else
                  binding.addresses
                  |> attrValues
                  |> map (ip: render match ip firewall)
                  |> lines
              )
            )
            |> lines
          )
          + "\n"
          + optionalString sockets ''
            ${interfaces surfaces.physical.binding.interfaces} meta l4proto udp socket cgroupv2 level 1 "cryonet.slice" accept
          ''
          + optionalString internal.babel.enable ''
            iifname "${tun}" ip6 saddr fe80::/10 udp dport 6696 accept
          ''
        );
        extraForwardRules = mkIf forwarding (lines [
          (
            guests
            |> mapAttrsToList (
              name: c:
              [
                "internal"
                "tailnet"
              ]
              |> map (
                plane:
                let
                  guest = c.config.mesh.surfaces.${plane};
                in
                optionalString (guest.binding != null) (
                  render ''${interfaces (ingress plane)} oifname "ve-${name}"'' guest.binding.addresses.v6
                    guest.firewall
                )
              )
              |> lines
            )
            |> lines
          )
          (optionalString relay ''iifname "${tun}" oifname "${tun}" accept'')
          (optionalString (guests != { }) ''
            oifname { ${
              guests
              |> attrNames
              |> map (name: "ve-${name}")
              |> quoted
            } } drop
            ${guests |> mapAttrsToList (name: _: ''iifname "ve-${name}" accept'') |> lines}
          '')
        ]);
      };

    networking.nftables.tables.mesh =
      mkIf (config.host.enable && (internal.enable || config.services.tailscale.enable || forwarding))
        {
          family = "inet";
          content =
            let
              ts = config.services.tailscale.interfaceName;
              ipv4 = networks.internal.prefixes.v4;
              ipv6 = networks.internal.prefixes.v6;
              tailnet = networks.tailnet;

              # Check the exact veth source before looking up the ingress plane.
              guestSources =
                guests
                |> mapAttrsToList (
                  name: c:
                  let
                    addresses = meshLib.containerAddresses cfg name;
                  in
                  ''
                    iifname "ve-${name}" ip saddr != ${c.localAddress} drop
                    iifname "ve-${name}" ip6 saddr { ::, fe80::/10${
                      optionalString (addresses != { }) ", ${concatStringsSep ", " (attrValues addresses)}"
                    } } ip6 hoplimit 255 icmpv6 type { nd-neighbor-solicit, nd-neighbor-advert } return
                    iifname "ve-${name}" meta nfproto ipv6 ${
                      optionalString (
                        addresses != { }
                      ) "ip6 saddr != { ${concatStringsSep ", " (attrValues addresses)} } "
                    }drop
                    ${
                      addresses
                      |> mapAttrsToList (
                        plane: addr:
                        ''iifname "ve-${name}" ip6 saddr ${addr} ip6 daddr != { ${
                          meshLib.prefixes networks plane |> filter (hasInfix ":") |> concatStringsSep ", "
                        } } drop''
                      )
                      |> lines
                    }
                  ''
                )
                |> lines;
              # A service address is valid only on its own plane, including locally routed traffic.
              bound =
                plane: prefix:
                let
                  proto = family prefix;
                  available = surfaces.${plane}.binding != null;
                  wrong = optionalString available "iifname != { ${quoted (ingress plane)} } ";
                in
                ''
                  ${wrong}${proto} saddr ${prefix} drop
                  ${wrong}${proto} daddr ${prefix} drop
                '';
            in
            ''
              chain origins {
                type filter hook prerouting priority raw; policy accept;
                iifname "lo" return
                ${guestSources}
                ${bound "internal" ipv4}
                ${bound "internal" ipv6}
                ${bound "tailnet" tailnet.prefixes.v4}
                ${bound "tailnet" tailnet.prefixes.v6}
                ${bound "tailnet" tailnet.routedPrefix}
                ${optionalString internal.enable ''
                  iifname "${tun}" ip saddr ${internal.addresses.v4} drop
                  iifname "${tun}" ip6 saddr ${internal.containerPrefix} drop
                  iifname "${tun}" ip saddr != ${ipv4} drop
                  iifname "${tun}" ip daddr != ${ipv4} drop
                  iifname "${tun}" ip6 saddr != { ${ipv6}, fe80::/10 } drop
                  iifname "${tun}" ip6 daddr != { ${ipv6}, fe80::/10, ff02::/16 } drop
                  ${optionalString relay ''
                    iifname "${tun}" ip daddr ${ipv4} ip daddr != ${internal.addresses.v4} notrack
                    iifname "${tun}" ip6 daddr ${ipv6} ip6 daddr != ${internal.containerPrefix} notrack
                  ''}
                ''}
                ${optionalString config.services.tailscale.enable ''
                  iifname "${ts}" ip6 saddr ${cfg.tailnet.routedPrefix} drop
                ''}
              }
              chain boundary {
                type filter hook forward priority filter - 10; policy accept;
                ${optionalString internal.enable ''
                  iifname "${tun}" oifname "${tun}" ${if relay then "accept" else "drop"}
                  iifname "${tun}" oifname != "ve-*" drop
                  oifname "${tun}" iifname != "ve-*" drop
                ''}
                iifname "${ts}" oifname != "ve-*" drop
                oifname "${ts}" iifname != "ve-*" drop
              }
              chain mss {
                type filter hook forward priority mangle; policy accept;
                tcp flags & (syn | rst) == syn tcp option maxseg size set rt mtu
              }
            '';
        };
  };
}
