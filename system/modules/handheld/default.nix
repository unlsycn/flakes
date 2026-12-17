{
  config,
  lib,
  user,
  ...
}:
with lib;
{
  options.handheld = {
    enable = mkEnableOption "the handheld gaming environment";
    hhd.enable = mkEnableOption "Handheld Daemon and its controller and power management integration";
  };

  config = mkMerge [
    (mkIf config.handheld.enable {
      graphical.enable = true;
      services = {
        desktopManager.gnome.enable = true;
        sunshine.enable = mkDefault true;
        printing.enable = mkDefault true;
        blueman.enable = mkDefault true;
      };

      # Disable GNOME IBus services to prevent a D-Bus collision.
      systemd.user.services."org.freedesktop.IBus.session.GNOME".enable = false;
      systemd.user.services."org.freedesktop.IBus.session.generic".enable = false;

      # enable Steam CEF remote debugging for decky-loader
      systemd.tmpfiles.settings."steam-cef-remote-debugging"."${
        config.users.users.${user}.home
      }/.local/share/Steam/.cef-enable-remote-debugging".f =
        {
          inherit user;
          group = "users";
        };
    })
    (mkIf config.handheld.hhd.enable {
      boot = mkIf config.services.tlp.enable {
        kernelModules = [ "acpi_call" ];
        extraModulePackages = with config.boot.kernelPackages; [ acpi_call ];
      };
      services.handheld-daemon = {
        enable = true;
        inherit user;
        ui.enable = true;
        adjustor = {
          enable = true;
          loadAcpiCallModule = true;
        };
      };
      # does not work with inputplumber
      services.inputplumber.enable = mkForce false;
      services.powerstation.enable = mkForce false;
      services.tuned.enable = mkForce false;
    })
  ];
}
