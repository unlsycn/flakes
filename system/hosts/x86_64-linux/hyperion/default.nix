{
  lib,
  pkgs,
  user,
  ...
}:
{
  imports = [
    ./hardware.nix
    ./hyperv.nix
  ];

  homeManagerProfiles = [
    "intimate"
  ];
  desktop.enable = true;

  environment.persistence."/persist".enable = true;

  home-manager.users.${user}.programs.onedrive = {
    enable = lib.mkForce false;
    # mount onedrive as a separate dataset
    persist = false;
  };

  users.users.${user} = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
    ];
    hashedPassword = "$6$zJg0P1UadaogMxN5$SifgGzUNYaK9kACNluny0j17LnFFfW4s.pjaCCPHJnQ.F55KFoEwoXJelhI7wughlksF0zNR.xwRQgpjR7X/0.";
    shell = pkgs.zsh;
  };

  services = {
    openvpn.deploy = true;
    zfs.enable = true;
  };

  services.tailscale.enable = true;
  mesh = {
    internal.id = 73;
  };

  networking.hostId = "c8197f08";

  system.stateVersion = "26.05"; # Dont touch it
}
