{ ... }:
let
  uplink = "eth0";
in
{
  networking = {
    hostId = "7f82dd29";
    nameservers = [
      "1.1.1.1"
      "8.8.8.8"
    ];
    usePredictableInterfaceNames = false;
  };

  systemd.network.networks."20-uplink" = {
    matchConfig.Name = uplink;
    networkConfig = {
      DHCP = "yes";
      IPv6AcceptRA = true;
    };
  };

  mesh = {
    internal = {
      id = 33;
      lighthouse.endpoint = "lonicera.unlsycn.com";
    };
    surfaces.physical.binding.interfaces = [ uplink ];
  };
  services = {
    tailscale = {
      enable = true;
      peerRelay.enable = true;
    };
    headscale.enable = true;
  };
}
