{
  container,
  lib,
  networks,
  ...
}:
with lib;
let
  inherit (container) addresses;
in
{
  system.stateVersion = mkDefault "26.11";
  environment.persistence."/persist" = {
    enable = mkDefault container.ephemeral;
    directories = [ "/var/lib/nixos" ];
  };

  networking = mkIf container.privateNetwork {
    useNetworkd = true;
    useHostResolvConf = false;
    nftables.enable = true;
    nameservers = [ container.hostAddress ];
  };
  services.resolved.enable = false;

  mesh.surfaces = mkIf container.privateNetwork (
    addresses
    |> mapAttrs (
      _: address: {
        binding = {
          interfaces = [ "eth0" ];
          addresses.v6 = address;
        };
      }
    )
  );

  systemd.network.networks."10-uplink" = mkIf container.privateNetwork {
    matchConfig.Name = "eth0";
    linkConfig.RequiredFamilyForOnline = mkIf (addresses != { }) "ipv6";
    address = addresses |> attrValues |> map (ip: "${ip}/128");
    networkConfig = {
      # Keep both addresses and proto boot routes installed by nspawn.
      KeepConfiguration = true;
      IPv6AcceptRA = false;
    };
    routes =
      let
        viaHost = source: destination: {
          Destination = destination;
          Gateway = "fe80::1";
          PreferredSource = source;
        };
      in
      (
        [
          networks.internal.prefixes.v4
          networks.tailnet.prefixes.v4
        ]
        |> map (prefix: {
          Destination = prefix;
          Type = "unreachable";
        })
      )
      ++ optional (addresses ? internal) (viaHost addresses.internal networks.internal.prefixes.v6)
      ++ optionals (addresses ? tailnet) (
        map (viaHost addresses.tailnet) [
          networks.tailnet.routedPrefix
          networks.tailnet.prefixes.v6
        ]
      );
  };
}
