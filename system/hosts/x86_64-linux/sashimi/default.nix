{
  pkgs,
  user,
  sshKeys,
  ...
}:
{
  imports = [
    ./hardware.nix
  ];

  isServer = true;

  boot.tmp.cleanOnBoot = true;

  zramSwap.enable = true;

  users.users = {
    root.openssh.authorizedKeys.keys = sshKeys;
    ${user} = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
      hashedPassword = "$y$j9T$XytWbhvURUIKxnZKVkpyo1$m9v.esADKX./tB7Z4pL/FjPwdulrv8pEpHNHcodJwF.";
      shell = pkgs.zsh;
    };
  };

  services = {
    zfs.enable = true;
    tailscale.enable = true;
  };
  mesh = {
    internal.id = 34;
    surfaces.physical.binding.interfaces = [ "eth0" ];
  };

  networking.hostId = "e018667a";

  system.stateVersion = "26.11";
}
