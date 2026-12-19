{
  pkgs,
  user,
  sshKeys,
  ...
}:
{
  imports = [
    ./hardware.nix
    ./networking.nix
  ];

  isServer = true;

  boot.tmp.cleanOnBoot = true;

  zramSwap.enable = true;

  users.users = {
    root.openssh.authorizedKeys.keys = sshKeys;
    ${user} = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
      hashedPassword = "$y$j9T$5MYTxINZU59.3J1JJziBY.$tRTpJxajjhwQnUFt855bwu/.WTWIprxWlLWE1gdaw5/";
      shell = pkgs.zsh;
    };
  };

  services = {
    zfs.enable = true;
    mihomo.enable = false;
    harmonia-dev = {
      cache = {
        enable = true;
        signKeyPaths = [ "/var/lib/secrets/harmonia.secret" ];
      };
      daemon.enable = true;
    };
    nixbot.enable = true;
  };

  containers = {
    llm.config.services.cliproxyapi.enable = true;
    fvtt.config = {
      services = {
        foundryvtt.enable = true;
        samba = {
          enable = true;
          settings.global = {
            "server string" = "Lonicera Via Tailnet";
            "netbios name" = "Lonicera-SMB";
          };
        };
      };
      users.users.${user} = {
        isSystemUser = true;
        group = "foundryvtt";
      };
    };
  };

  system.stateVersion = "23.11";
}
