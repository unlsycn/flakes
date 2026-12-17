{
  config,
  lib,
  user,
  pkgs,
  inputs,
  ...
}:
with lib;
{
  imports = [ inputs.jovian-nixos.nixosModules.default ];

  config = mkIf config.handheld.enable {
    jovian = {
      steam = {
        enable = true;
        autoStart = true;
        inherit user;
        desktopSession = "gnome";
        inputMethod = {
          # FIXME
          enable = false;
          methods = [ "pinyin" ];
        };
      };
      steamos.useSteamOSConfig = true;
      decky-loader = {
        enable = true;
        inherit user;
        extraPackages = with pkgs; [
          ryzenadj
        ];
      };
    };
  };
}
