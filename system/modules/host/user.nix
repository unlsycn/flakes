{
  config,
  lib,
  pkgs,
  user,
  sshKeys,
  ...
}:
with lib;
{
  config = mkIf config.host.enable {
    users.mutableUsers = mkDefault false;

    # https://github.com/NixOS/nixpkgs/issues/6481
    systemd.tmpfiles.rules =
      config.users.users
      |> attrValues
      |> filter (account: account.createHome)
      |> map (
        account: "d ${escapeShellArg account.home} ${account.homeMode} ${account.name} ${account.group}"
      );

    users.users.${user} = {
      openssh.authorizedKeys.keys = mkIf config.services.openssh.enable sshKeys;
      extraGroups =
        optional config.services.foundryvtt.enable "foundryvtt"
        ++ optional config.networking.networkmanager.enable "networkmanager"
        ++ optional config.services.sunshine.enable "uinput";
    };

    environment.persistence."/persist".users.${user}.directories = [
      ".nix"
    ]
    ++ optional config.services.sunshine.enable {
      directory = ".config/sunshine";
      mode = "0700";
    };

    systemd.services.promote-ssh-key-to-user-age = mkIf config.services.openssh.enable {
      description = "Convert host SSH key to age key for user Home Manager";
      wantedBy = [ "multi-user.target" ];

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };

      script =
        let
          userAgeKeyFile = config.home-manager.users.${user}.sops.age.keyFile;
        in
        ''
          if [ -f /etc/ssh/ssh_host_ed25519_key ]; then
            install -d -o ${user} -g users "$(dirname "$(dirname "${userAgeKeyFile}")")"
            install -d -m 700 -o ${user} -g users "$(dirname "${userAgeKeyFile}")"

            ${getExe pkgs.ssh-to-age} -private-key -i /etc/ssh/ssh_host_ed25519_key > "${userAgeKeyFile}"

            chown ${user}:users "${userAgeKeyFile}"
            chmod 600 "${userAgeKeyFile}"

            echo "Host SSH key has been promoted to ${userAgeKeyFile}"
          else
            echo "Host SSH key not found, skipping conversion."
            exit 1
          fi
        '';
    };
  };
}
