{ config, lib, ... }:
with lib;
let
  cfg = config.services.hydra;
in
{
  config = mkIf cfg.enable {
    services.hydra = {
      port = 30073;
      listenHost = "127.0.0.1";
      hydraURL = config.mesh.services.hydra.endpoints.internal.url;
      smtpHost = "smtp.qiye.aliyun.com";
      notificationSender = "hydra@unlsycn.com";
      minimumDiskFree = 4;
      useSubstitutes = true;
    };

    mesh.services.hydra = {
      http.internalPort = cfg.port;
      exposure.internal = true;
    };
  };
}
