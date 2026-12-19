{
  config,
  lib,
  user,
  ...
}:
with lib;
{
  config = mkIf config.host.enable {
    users.mutableUsers = mkDefault false;

    # FIXME: https://github.com/NixOS/nixpkgs/issues/6481
    systemd.tmpfiles.rules =
      config.users.users
      |> attrValues
      |> filter (account: account.createHome)
      |> map (
        account: "d ${escapeShellArg account.home} ${account.homeMode} ${account.name} ${account.group}"
      );

    environment.persistence."/persist".users.${user}.directories = [ ".nix" ];
  };
}
