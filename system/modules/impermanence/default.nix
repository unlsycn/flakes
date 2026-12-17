{
  lib,
  config,
  inputs,
  ...
}:
with lib;
{
  imports = [ inputs.impermanence.nixosModules.impermanence ];
  config.environment.persistence."/persist" = mkIf config.host.enable {
    enable = mkDefault false;
    hideMounts = true;
    files = [ "/etc/machine-id" ];
    directories = [ "/var" ];
  };
}
