{ config, lib, ... }:
with lib;
{
  config = mkIf config.host.enable {
    programs.mosh.enable = true;
    services.openssh = {
      enable = true;
      ports = [ 19722 ];
    };
  };
}
