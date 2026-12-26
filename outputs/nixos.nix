{
  self,
  inputs,
  lib,
  ...
}:
with builtins;
{
  flake = {
    nixosConfigurations =
      with self.lib.buildConfigurationPhases;
      ../system/hosts
      |> readDir
      |> attrNames
      |> map (
        system:
        ../system/hosts/${system}
        |> readDir
        |> attrNames
        |> map (host: genNixosConfiguration system host)
      )
      |> lib.flatten
      |> listToAttrs;

    deploy.nodes =
      self.nixosConfigurations
      |> lib.mapAttrs (
        name: cfg: {
          hostname = name;
          sshUser = if cfg.config.isServer then "root" else "unlsycn";
          sshOpts = [
            "-p"
            (cfg.config.services.openssh.ports |> lib.head |> toString)
          ];
          interactiveSudo = if cfg.config.isServer then false else true;
          profiles.system = {
            user = "root";
            path =
              cfg.config.system.build.deployProfile
                or (inputs.deploy-rs.lib.${cfg.pkgs.stdenv.hostPlatform.system}.activate.nixos cfg);
          };
        }
      );
  };

  perSystem =
    {
      lib,
      system,
      ...
    }:
    {
      checks =
        self.nixosConfigurations
        |> lib.filterAttrs (_: cfg: cfg.pkgs.stdenv.hostPlatform.system == system)
        |> lib.mapAttrs' (name: cfg: lib.nameValuePair "nixos-${name}" cfg.config.system.build.toplevel);
    };
}
