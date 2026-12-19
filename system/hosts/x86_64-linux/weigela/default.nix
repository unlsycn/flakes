{
  pkgs,
  sshKeys,
  user,
  ...
}:
let
  uplink = "eth0";
  ipv4 = "187.53.82.249";
in
{
  imports = [ ./hardware.nix ];

  isServer = true;
  boot.tmp.cleanOnBoot = true;
  zramSwap.enable = true;

  networking = {
    hostId = "8f85b155";
    usePredictableInterfaceNames = false;
    useDHCP = false;
    nameservers = [
      "172.16.36.100"
      "172.16.36.101"
      "1.1.1.1"
    ];
  };
  systemd.network.networks."20-uplink" = {
    matchConfig.Name = uplink;
    address = [
      "${ipv4}/24"
      "2001:df1:7880:6::a7f/64"
    ];
    routes = [
      { Gateway = "187.53.82.254"; }
      { Gateway = "2001:df1:7880:6::1"; }
    ];
    networkConfig.IPv6AcceptRA = false;
  };

  mesh = {
    internal = {
      id = 36;
      lighthouse.endpoint = ipv4;
      relay.enable = true;
    };
    surfaces.physical.binding.interfaces = [ uplink ];
  };

  services = {
    zfs.enable = true;
    mihomo.enable = false;
    tailscale = {
      enable = true;
      peerRelay.enable = true;
    };
  };

  users.users = {
    root.openssh.authorizedKeys.keys = sshKeys;
    ${user} = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
      hashedPassword = "$y$j9T$CErQVuTsddfc/E4xbey8c0$BPcoIDnJ47NaPCgbVAOW12Z95d2enWvxnze.HrGqZu0";
      shell = pkgs.zsh;
    };
  };

  system.stateVersion = "26.11";
}
