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
    llm.config =
      { config, ... }:
      {
        services = {
          mihomo = {
            enable = true;
            tunMode = false;
          };
          cliproxyapi = {
            enable = true;
            settings.requests.proxy-url = "http://127.0.0.1:${toString config.services.mihomo.settings.mixed-port}";
          };
        };
        systemd.services.cliproxyapi = {
          wants = [ "mihomo.service" ];
          after = [ "mihomo.service" ];
        };
      };

    fvtt = {
      bindMounts."/var/lib/foundryvtt".isReadOnly = false;
      config = {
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
        # Keep the existing dataset ownership and Samba account identity.
        users.groups.foundryvtt.gid = 996;
        users.users = {
          foundryvtt.uid = 996;
          ${user} = {
            uid = 1000;
            isSystemUser = true;
            group = "foundryvtt";
          };
        };
      };
    };
  };

  # Require the nested ZFS mounts before nspawn binds the tree recursively.
  systemd.services."container@fvtt".unitConfig = {
    RequiresMountsFor = [ "/var/lib/foundryvtt/Data/worlds" ];
    AssertPathIsMountPoint = [
      "/var/lib/foundryvtt"
      "/var/lib/foundryvtt/Data"
      "/var/lib/foundryvtt/Data/worlds"
    ];
  };

  system.stateVersion = "23.11";
}
