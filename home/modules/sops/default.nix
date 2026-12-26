{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
{
  options.sops.control = {
    deploySecrets = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to deploy sops secrets";
    };
    deploySshSecrets = mkOption {
      type = types.bool;
      default = false;
    };
    deployPrivateFiles = mkOption {
      type = types.bool;
      default = false;
    };
  };

  config = {
    sops.age.keyFile = "${config.xdg.configHome}/age/key";
    sops.decryptionOrder = mkDefault [
      "age"
      "pgp"
    ];

    sops.instances.admin-ssh =
      mkIf (config.sops.control.deploySecrets && config.sops.control.deploySshSecrets)
        {
          gnupg.home = config.programs.gpg.homedir;
          defaultSymlinkPath = "${config.xdg.configHome}/sops-nix/admin/ssh";
          activation = {
            mode = "async";
            target = "graphical-session.target";
          };
        };

    systemd.user.services.sops-nix = mkIf (config.sops.secrets != { }) {
      Unit = {
        StartLimitIntervalSec = 300;
        StartLimitBurst = 5;
      };
      Service = {
        # Ordering still permits PGP fallback. Keep interactive prompts in the admin service.
        Environment = [
          "GNUPGHOME=${pkgs.emptyDirectory}"
          "SOPS_GPG_EXEC=${getExe' pkgs.coreutils "false"}"
        ];
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };
  };
}
