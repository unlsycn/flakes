{
  container,
  lib,
  networks,
  ...
}:
with lib;
{
  system.stateVersion = mkDefault "26.11";
  environment.persistence."/persist" = {
    enable = mkDefault container.ephemeral;
    directories = [ "/var/lib/nixos" ];
  };

  networking = mkIf container.privateNetwork {
    useNetworkd = true;
    useHostResolvConf = false;
    nameservers = [ container.hostAddress ];
  };
  services.resolved.enable = false;

  systemd.network.networks."10-uplink" = mkIf container.privateNetwork {
    matchConfig.Name = "eth0";
    networkConfig = {
      # Retain the proto boot routes installed by the container init script.
      KeepConfiguration = true;
      IPv6AcceptRA = false;
    };
    routes =
      [
        networks.internal.prefixes.v4
        networks.tailnet.prefixes.v4
      ]
      |> map (prefix: {
        Destination = prefix;
        Type = "unreachable";
      });
  };
}
