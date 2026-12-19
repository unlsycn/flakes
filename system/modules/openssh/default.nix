{
  config,
  lib,
  user,
  sshKeys,
  ...
}:
with lib;
let
  cfg = config.services.openssh;
in
{
  config = mkIf cfg.enable {
    users.users = mkIf config.host.enable {
      ${user}.openssh.authorizedKeys.keys = sshKeys;
    };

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
      physical.firewall.allowedTCPPorts = mkIf config.host.enable cfg.ports;
      tailscale.firewall.allowedTCPPorts = mkIf config.services.tailscale.enable cfg.ports;
      internal.firewall.allowedTCPPorts = mkIf (config.mesh.surfaces.internal.binding != null) cfg.ports;
    };
  };
}
