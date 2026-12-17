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
  private = managedContainers |> filterAttrs (_: c: c.privateNetwork);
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

  config = mkIf (config.host.enable && private != { }) {
    assertions = [
      {
        assertion =
          private
          |> attrNames
          |> map meshLib.containerId
          |> (
            ids:
            allUnique ids
            && all (
              id:
              !(elem id [
                "0000:0000:0000:0000"
                "0000:0000:0000:0001"
              ])
            ) ids
          );
        message = "Container IPv6 addresses must be unique and distinct from the host.";
      }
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
          routes =
            meshLib.containerAddresses config.mesh name
            |> attrValues
            |> map (ip: {
              Destination = "${ip}/128";
            });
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
      content =
        let
          wan = config.mesh.surfaces.physical.binding.interfaces or [ ];
        in
        ''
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
