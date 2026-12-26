{
  config,
  inputs,
  lib,
  managedContainers,
  pkgs,
  user,
  ...
}:
with lib;
let
  host = config;
  withSecrets = managedContainers |> filterAttrs (_: c: c.config.sops.secrets != { });
in
{
  imports = [ inputs.sops-nix.nixosModules.sops ];

  options.containers = mkOption {
    type = types.attrsOf (
      types.submodule (
        {
          name,
          config,
          ...
        }:
        {
          config = mkIf (config.managed && config.config.sops.secrets != { }) {
            extraFlags = [
              "--load-credential=container.age:${host.sops.secrets."containers/${name}".path}"
            ];
          };
        }
      )
    );
  };

  config = mkMerge [
    (mkIf (config.sops.secrets != { }) {
      sops.decryptionOrder = mkDefault [
        "age"
        "pgp"
      ];
    })

    (mkIf (config.boot.isNspawnContainer && config.sops.secrets != { }) {
      sops = {
        age = {
          keyFile = "/run/credentials/@system/container.age";
          sshKeyPaths = [ ];
        };
        gnupg.sshKeyPaths = [ ];
        useSystemdActivation = true;
      };
    })

    (mkIf (config.host.enable && config.services.openssh.enable) {
      systemd.services.promote-ssh-key-to-user-age = {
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
    })

    (mkIf config.host.enable {
      sops.secrets =
        let
          dir = ../../hosts/${pkgs.stdenv.hostPlatform.system}/${config.networking.hostName}/_generated;
        in
        withSecrets
        |> mapAttrs' (
          name: _:
          nameValuePair "containers/${name}" {
            sopsFile = dir + "/${name}.age";
            format = "binary";
            restartUnits = [ "container@${name}.service" ];
          }
        );

      systemd.services = mkIf config.sops.useSystemdActivation (
        withSecrets
        |> mapAttrs' (
          name: _:
          nameValuePair "container@${name}" {
            requires = [ "sops-install-secrets.service" ];
            after = [ "sops-install-secrets.service" ];
          }
        )
      );
    })
  ];
}
