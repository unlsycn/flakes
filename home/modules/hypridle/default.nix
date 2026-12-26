{
  config,
  lib,
  pkgs,
  ...
}:
let
  notify-send = "${pkgs.libnotify}/bin/notify-send";
  hyprctl = lib.getExe' pkgs.hyprland "hyprctl";
  systemctl = "${pkgs.systemd}/bin/systemctl";
in
with lib;
{
  options.services.hypridle.suspendOnIdle = mkOption {
    type = types.bool;
    default = true;
    description = "Suspend the system after 30 minutes of inactivity.";
  };

  config = mkIf config.services.hypridle.enable {
    services.hypridle.settings = {
      general = {
        after_sleep_cmd = "${hyprctl} dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
      };

      listener = [
        {
          timeout = 1140;
          on-timeout = "${notify-send} 'You are idle!'";
          on-resume = "${notify-send} 'Welcome back'";
        }
        {
          timeout = 1200;
          on-timeout = "${hyprctl} dispatch 'hl.dsp.dpms({ action = \"disable\" })'";
          on-resume = "${hyprctl} dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
        }
      ]
      ++ optional config.services.hypridle.suspendOnIdle {
        timeout = 1800;
        on-timeout = "${systemctl} suspend";
      };
    };
  };
}
