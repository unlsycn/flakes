{
  config,
  inputs,
  lib,
  managedContainers,
  pkgs,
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
