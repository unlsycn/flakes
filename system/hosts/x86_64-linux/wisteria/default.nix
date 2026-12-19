{
  pkgs,
  sshKeys,
  user,
  ...
}:
let
  uplink = "eth0";
  ipv4 = "23.148.28.23";
in
{
  imports = [ ./hardware.nix ];

  isServer = true;
  boot.tmp.cleanOnBoot = true;
  zramSwap.enable = true;

  networking = {
    hostId = "89831f5f";
    usePredictableInterfaceNames = false;
    useDHCP = false;
    nameservers = [
      "8.8.8.8"
      "2001:4860:4860::8888"
    ];
  };
  systemd.network.networks."20-uplink" = {
    matchConfig.Name = uplink;
    address = [
      "${ipv4}/24"
      "2400:c620:27:22::29/56"
    ];
    routes = [
      { Gateway = "23.148.28.1"; }
      { Gateway = "2400:c620:27::1"; }
    ];
    networkConfig.IPv6AcceptRA = false;
  };

  mesh = {
    internal = {
      id = 35;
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
      hashedPassword = "$y$j9T$CU1GI/AitIxU15naa0DZ6/$eIambJYNOTH.DFpBrq2imI.9/Jt75DP6vC823gHviS9";
      shell = pkgs.zsh;
    };
  };

  system.stateVersion = "26.11";
}
