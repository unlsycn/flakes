{
  lib,
  inputs,
  withSystem,
  user,
  ...
}:
with inputs;
with builtins;
with lib;
let
  inherit (inputs.nixpkgs.lib) nixosSystem;
  moduleDirs =
    ./modules
    |> readDir
    |> filterAttrs (_: type: type == "directory")
    |> mapAttrs (name: _: ./modules/${name});
in
{
  imports =
    moduleDirs
    |> attrValues
    |> map (dir: dir + "/flake-module.nix")
    |> filter pathExists;

  flake = {
    nixosModules = moduleDirs;

    lib.buildConfigurationPhases = {
      genNixosConfiguration = system: host: {
        name = host;
        value = withSystem system (
          {
            system,
            inputs',
            pkgs,
            ...
          }:
          with inputs;
          nixosSystem {
            inherit pkgs system;
            specialArgs = {
              inherit
                inputs
                inputs'
                user
                ;
              hostName = host;
              sshKeys = ssh-keys |> readFile |> splitString "\n";
            };
            modules = attrValues self.nixosModules ++ [
              { host.enable = true; }
              ./hosts/${system}/${host}
              ./modules/handheld/jovian.nix
              disko.nixosModules.disko
              sops-nix.nixosModules.sops
              home-manager.nixosModules.home-manager
              (self.lib.buildConfigurationPhases.genHomeModuleForHost {
                inherit user;
                extraSpecialArgs = {
                  inherit
                    pkgs
                    user
                    inputs
                    inputs'
                    ;
                };
              })
            ];
          }
        );
      };
    };
  };
}
