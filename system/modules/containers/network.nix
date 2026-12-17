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
  isHost = config.host.enable;
  private = managedContainers |> filterAttrs (_: c: c.privateNetwork);
  wan = config.mesh.surfaces.public.interfaces;
in
{
  options.containers = mkOption {
    type = types.attrsOf (
      types.submodule (
        {
          name,
          config,
          ...
        }:
        {
          config = mkIf (config.managed && config.privateNetwork) (
            meshLib.containerLink networks name |> mapAttrs (_: mkDefault)
          );
        }
      )
    );
  };

  config = mkIf (isHost && private != { }) {
    assertions = [
      {
        assertion = private |> attrNames |> all (name: stringLength "ve-${name}" <= 15);
        message = "Managed container names must fit the Linux ve-<name> interface name (15 bytes).";
      }
      {
        assertion =
          private
          |> attrValues
          |> concatMap (c: [
            c.hostAddress
            c.localAddress
          ])
          |> allUnique;
        message = "Container IPv4 links on this host must have distinct addresses.";
      }
    ];

    systemd.network.networks =
      private
      |> mapAttrs' (
        name: _:
        nameValuePair "10-ve-${name}" {
          matchConfig.Name = "ve-${name}";
          address = [ "fe80::1/64" ];
          networkConfig = {
            KeepConfiguration = true;
            IPv6SendRA = false;
            IPMasquerade = false;
          };
          linkConfig.RequiredForOnline = false;
        }
      );

    services.resolved = {
      enable = true;
      settings.Resolve.DNSStubListenerExtra = private |> attrValues |> map (c: c.hostAddress);
    };

    networking.firewall.extraInputRules =
      private
      |> mapAttrsToList (
        name: c: ''
          iifname "ve-${name}" ip saddr ${c.localAddress} ip daddr ${c.hostAddress} meta l4proto { tcp, udp } th dport 53 accept
        ''
      )
      |> concatStringsSep "\n";

    networking.nftables.tables.container-egress = {
      family = "ip";
      content = ''
        chain source {
          type filter hook prerouting priority raw; policy accept;
          ${
            private
            |> mapAttrsToList (name: c: ''iifname "ve-${name}" ip saddr != ${c.localAddress} drop'')
            |> concatStringsSep "\n"
          }
        }
        chain nat {
          type nat hook postrouting priority srcnat; policy accept;
          ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16, 198.18.0.0/15, 224.0.0.0/3 } return
          ${optionalString (wan != [ ]) (
            private
            |> mapAttrsToList (
              name: c: ''
                iifname "ve-${name}" ip saddr ${c.localAddress} oifname { ${
                  wan |> map builtins.toJSON |> concatStringsSep ", "
                } } masquerade
              ''
            )
            |> concatStringsSep "\n"
          )}
        }
      '';
    };
  };
}
