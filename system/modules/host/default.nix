{
  config,
  lib,
  pkgs,
  hostName,
  ...
}:
with lib;
{
  imports = [
    ./network.nix
    ./nix.nix
    ./security.nix
    ./services.nix
    ./user.nix
  ];

  options.host.enable = mkEnableOption "the managed host baseline";

  config = mkIf config.host.enable {
    networking.hostName = hostName;
    time.timeZone = mkDefault "Asia/Shanghai";
    i18n.defaultLocale = "en_US.UTF-8";

    # A filesystem module can select a compatible kernel with mkDefault.
    boot.kernelPackages = mkOverride 1100 pkgs.linuxPackages_latest;
    services.logind.settings.Login.HandlePowerKey = mkDefault "hibernate";
    powerManagement.powertop.enable = true;
    programs.nix-ld.enable = true;
    programs.zsh = {
      enable = true;
      enableGlobalCompInit = false;
    };
  };
}
