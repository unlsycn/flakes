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
      hashedPassword = "$y$j9T$vuizYbpJtFD5LDsQwiqp20$JzCV3wHnoEJ7fXDGPZDQBImGnMoEDmTYF5mSLfbfT45";
      shell = pkgs.zsh;
    };
  };

  services.zfs.enable = true;

  services.tailscale.enable = true;
  mesh = {
    internal.id = 34;
    surfaces.physical.binding.interfaces = [ "eth0" ];
  };

  networking.hostId = "e018667a";

  system.stateVersion = "23.11";
}
