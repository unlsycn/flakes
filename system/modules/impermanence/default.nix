{
  config,
  inputs,
  lib,
  managedContainers,
  ...
}:
with lib;
let
  stateDir = name: "/var/lib/container-state/${name}";
in
{
  imports = [ inputs.impermanence.nixosModules.impermanence ];

  options.containers = mkOption {
    type = types.attrsOf (
      types.submodule (
        {
          config,
          name,
          ...
        }:
        {
          config.bindMounts = mkIf (config.managed && config.ephemeral) {
            "/persist" = {
              hostPath = stateDir name;
              isReadOnly = false;
            };
            # User activation needs the UID/GID maps before guest mounts are ready.
            "/var/lib/nixos" = {
              hostPath = "${stateDir name}/var/lib/nixos";
              isReadOnly = false;
            };
          };
        }
      )
    );
  };

  config = mkIf config.host.enable {
    environment.persistence."/persist" = {
      enable = mkDefault false;
      hideMounts = true;
      files = [ "/etc/machine-id" ];
      directories = [ "/var" ];
    };

    systemd.tmpfiles.rules =
      managedContainers
      |> filterAttrs (_: c: c.ephemeral)
      |> mapAttrsToList (name: _: "d ${stateDir name}/var/lib/nixos 0755 root root -");
  };
}
