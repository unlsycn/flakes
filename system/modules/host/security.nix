{ config, lib, ... }:
with lib;
{
  config = mkIf config.host.enable {
    security = {
      sudo = {
        enable = true;
        wheelNeedsPassword = true;
        keepTerminfo = true;
        execWheelOnly = true;
      };
      doas = {
        enable = true;
        wheelNeedsPassword = true;
        extraRules = [
          {
            groups = [ "wheel" ];
            keepEnv = true;
            persist = true;
          }
        ];
      };
    };
  };
}
