{
  config,
  lib,
  ...
}:
with lib;
let
  cfg = config.services.openssh;
in
{
  config = mkIf cfg.enable {
    environment.persistence."/persist" = {
      files = [
        "/etc/ssh/ssh_host_ed25519_key.pub"
        "/etc/ssh/ssh_host_ed25519_key"
        "/etc/ssh/ssh_host_rsa_key.pub"
        "/etc/ssh/ssh_host_rsa_key"
      ];
    };

    services.openssh.settings.PasswordAuthentication = false;
    services.openssh.openFirewall = false;

    # incoming sessions carry TERM values of whichever terminal connects
    environment.enableAllTerminfo = true;

    programs.ssh.startAgent = true;

    mesh.surfaces = {
      public.allowedTCPPorts = cfg.ports;
      nebula.allowedTCPPorts = mkIf config.mesh.nebula.enable cfg.ports;
      tailnet.allowedTCPPorts = mkIf config.mesh.tailnet.enable cfg.ports;
    };
  };
}
