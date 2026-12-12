{
  description = "UnlsycNix Flake";

  inputs = {
    nixpkgs.url = "nixpkgs/nixos-unstable";
    # contour and zotero are broken until nixpkgs PRs #569719 and #569006 land
    nixpkgs-pin.url = "github:NixOS/nixpkgs/ef34387ddd751e1ab8857adf4676492d32eb24ec";
    flake-parts.url = "github:hercules-ci/flake-parts";
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    vscode-server = {
      url = "github:nix-community/nixos-vscode-server";
      inputs.flake-parts.follows = "flake-parts";
    };
    vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rose-pine-hyprcursor = {
      url = "github:ndom91/rose-pine-hyprcursor";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:unlsycn/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    jovian-nixos = {
      url = "github:unlsycn/Jovian-NixOS";
      # TODO: follow nixpkgs
    };
    foundryvtt = {
      url = "github:reckenrode/nix-foundryvtt";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };
    catppuccin = {
      url = "github:catppuccin/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      # No nixpkgs follows: stay on upstream's pin so cache hits.
    };
    cliproxyapi-models = {
      url = "github:router-for-me/models";
      flake = false;
    };
    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    harmonia = {
      url = "github:nix-community/harmonia";
      inputs = {
        nixpkgs.follows = "nixpkgs";
      };
    };
    nixbot = {
      url = "github:Mic92/nixbot";
      inputs = {
        nixpkgs.follows = "nixpkgs";
      };
    };
    nix-dram = {
      url = "github:dramforever/nix-dram";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nvf = {
      url = "github:notashelf/nvf";
      inputs = {
        nixpkgs.follows = "nixpkgs";
      };
    };
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ssh-keys = {
      url = "https://github.com/unlsycn.keys";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-parts,
      ...
    }@inputs:
    let
      user = "unlsycn";
      overlays = import ./overlays {
        lib = nixpkgs.lib;
        inherit inputs;
      };
      overlaysList = builtins.attrValues overlays ++ [
        inputs.nix-dram.overlay
        inputs.vscode-extensions.overlays.default
        (_: prev: {
          inherit (inputs.nixpkgs-pin.legacyPackages.${prev.stdenv.hostPlatform.system})
            contour
            zotero
            ;
        })
      ];
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];

      imports = [
        ./system
        ./home
        ./outputs/nixos.nix
        ./outputs/home.nix
        ./outputs/topology.nix
        inputs.git-hooks.flakeModule
      ];
      _module.args = { inherit user; };

      flake =
        { lib, ... }:
        with lib;
        {
          options.lib.buildConfigurationPhases = with types; mkOption { type = attrsOf raw; };

          config = {
            inherit overlays;
          };
        };

      perSystem =
        {
          config,
          inputs',
          pkgs,
          system,
          ...
        }:
        {
          _module.args.pkgs = import nixpkgs {
            inherit system;
            overlays = overlaysList;
            config = {
              allowUnfree = true;
            };
          };

          formatter = pkgs.nixfmt;

          apps.update-nebula-certs = {
            type = "app";
            program = "${pkgs.callPackage ./scripts/update-nebula-certs.nix { }}/bin/update-nebula-certs";
            meta.description = "Regenerate Nebula certificates and the topology lock file";
          };
          apps.seed-foundryvtt-zip = {
            type = "app";
            program = "${pkgs.callPackage ./scripts/seed-foundryvtt-zip.nix { }}/bin/seed-foundryvtt-zip";
            meta.description = "Seed a FoundryVTT release zip into the nix store";
          };

          pre-commit = {
            check.enable = false;
            settings = {
              hooks = {
                nixfmt = {
                  enable = true;
                };
                nebula-certs = {
                  enable = true;
                  name = "nebula-certs";
                  entry = config.apps.update-nebula-certs.program;
                  pass_filenames = false;
                };
              };
            };
          };

          devShells.default = pkgs.mkShell {
            shellHook = config.pre-commit.installationScript;
            packages = with pkgs; [
              nixd
              home-manager
              nvfetcher
              sops
              disko
              nebula
              deploy-rs
            ];

            nativeBuildInputs = [ inputs'.sops-nix.packages.sops-import-keys-hook ];
          };
        };
    };
}
