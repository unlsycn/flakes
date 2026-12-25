{
  config,
  lib,
  options,
  user,
  ...
}:
with lib;
let
  cfg = config.programs.hyprland;
in
{
  options.programs.hyprland.monitors = mkOption {
    default = { };
    description = "Hyprland monitor rules keyed by logical name.";
    type = types.attrsOf (
      types.submodule (
        { name, ... }:
        {
          freeformType = types.attrsOf types.anything;
          options = {
            output = mkOption { type = types.str; };
            mode = mkOption { type = types.str; };
            scale = mkOption { type = types.either types.number (types.enum [ "auto" ]); };
            position = mkOption {
              type = types.str;
              default = "0x0";
            };
          };

          config = mkIf (name == "philips") {
            output = mkDefault "desc:Philips Consumer Electronics Company PHL24M1N5500Z";
            mode = mkDefault "highrr";
            scale = mkDefault 1.25;
          };
        }
      )
    );
  };

  config = mkIf (config.host.enable && cfg.enable) (
    optionalAttrs (options ? home-manager) {
      home-manager.users.${user}.wayland.windowManager.hyprland.settings.monitor =
        cfg.monitors |> attrValues;
    }
  );
}
