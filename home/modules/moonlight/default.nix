{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.programs.moonlight;
in
{
  options.programs.moonlight = {
    enable = mkEnableOption "Moonlight game streaming client";
    package = mkPackageOption pkgs "moonlight-qt" { };
  };

  config = mkIf cfg.enable {
    home.packages = [ cfg.package ];

    home.persistence."/persist".directories = [
      {
        directory = ".config/Moonlight Game Streaming Project";
        mode = "0700";
      }
    ];
  };
}
