{
  self,
  lib,
  inputs,
  meshLib,
  ...
}:
with inputs;
with builtins;
with lib;
let
  llm = self.mesh-topology.services.llm or { endpoints = { }; };
  gateway = endpoint: mkDefault (endpoint.url or (throw "No reachable HTTP endpoint for llm"));
in
{
  flake = {
    homeModules =
      ./modules
      |> readDir
      |> filterAttrs (name: type: type == "directory")
      |> mapAttrs (module: _: ./modules/${module});

    lib.buildConfigurationPhases = rec {
      genSharedHomeConfiguration =
        let
          profileList = ./profiles |> readDir |> attrNames;
        in
        profiles: {
          imports =
            (profileList |> map (profile: ./profiles/${profile}))
            ++ attrValues self.homeModules
            ++ [
              vscode-server.homeModules.default
              sops-nix.homeManagerModules.sops
              zen-browser.homeModules.beta
            ];

          profile =
            profileList
            |> map (profile: {
              name = "${profile}";
              value = {
                enable = builtins.elem "${profile}" profiles;
              };
            })
            |> listToAttrs;

          home.stateVersion = "24.05"; # Dont touch it
        };

      genHomeConfigurationForStandalone =
        profiles:
        {
          user,
          pkgs,
          extraSpecialArgs,
        }:
        (inputs.home-manager.lib.homeManagerConfiguration {
          inherit pkgs extraSpecialArgs;
          modules = [
            (genSharedHomeConfiguration profiles)
            {
              programs.llm-cli.gateway.url = gateway (meshLib.selectEndpoint [ "tailnet" ] llm);
              nix.package = pkgs.nix-dram;
              home.username = "${user}";
              home.homeDirectory = "/home/${user}";
              programs.home-manager.enable = true;
            }
            {
              # placeholder for impermanence config
              options.home.persistence = with types; mkOption { type = attrsOf raw; };
            }
          ];
        });

      genHomeModuleForHost =
        { user, extraSpecialArgs }:
        (
          { config, lib, ... }:
          with lib;
          {
            options.homeManagerProfiles = mkOption {
              type = with types; listOf str;
              description = "Home Manager profiles to enable";
            };

            config = {
              homeManagerProfiles = [
                "cli"
              ]
              ++ optionals config.isServer [ "server" ]
              ++ optionals config.desktop.enable [ "desktop" ]
              ++ optionals config.handheld.enable [ "handheld" ]
              ++ optionals config.environment.persistence."/persist".enable [ "stateless" ];

              home-manager = {
                users.${user} = {
                  imports = [ (genSharedHomeConfiguration config.homeManagerProfiles) ];
                  programs.llm-cli.gateway.url = gateway (meshLib.resolveService config.mesh.surfaces llm);
                };
                useGlobalPkgs = true;
                useUserPackages = true;
                inherit extraSpecialArgs;
              };
            };
          }
        );

    };
  };
}
