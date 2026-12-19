{
  config,
  inputs,
  meshLib,
  lib,
  pkgs,
  ...
}:
with lib;
{
  imports = [ ./network.nix ];

  options.containers = mkOption {
    type =
      let
        isHost = config.host.enable;
        hostMesh = config.mesh;
        container =
          {
            config,
            options,
            name,
            ...
          }:
          let
            opt = options.config;
            baseline = {
              file = toString ./guest.nix;
              value = {
                imports = attrValues inputs.self.nixosModules ++ [ ./guest.nix ];
                nixpkgs.pkgs = mkDefault pkgs;
                _module.args.container = {
                  inherit (config) hostAddress privateNetwork ephemeral;
                  mountPoints = config.bindMounts |> attrValues |> map (mount: mount.mountPoint);
                  addresses = meshLib.containerAddresses hostMesh name;
                };
              };
            };
          in
          {
            options.managed = mkOption {
              type = types.bool;
              readOnly = true;
              internal = true;
              default = isHost && opt.isDefined;
            };

            # Native merge evaluates NixOS. Leave the original result lazy so
            # inline definitions and the baseline are evaluated together, once.
            options.config = mkOption {
              apply =
                original:
                if isHost then opt.type.merge opt.loc (opt.definitionsWithLocations ++ [ baseline ]) else original;
            };

            config = mkIf config.managed {
              specialArgs.inputs = {
                inherit (inputs)
                  cryonet
                  foundryvtt
                  harmonia
                  impermanence
                  nixbot
                  sops-nix
                  cliproxyapi-models
                  ;
              };
              autoStart = mkDefault true;
              privateNetwork = mkDefault true;
              ephemeral = mkDefault true;
            };
          };
      in
      types.attrsOf (types.submodule container);
  };

  config._module.args.managedContainers = config.containers |> filterAttrs (_: c: c.managed);
}
