{
  config,
  lib,
  pkgs,
  user,
  ...
}:
with lib;
{
  config = mkIf config.host.enable {
    nix = {
      package = pkgs.nix-dram;
      settings = {
        auto-optimise-store = true;
        experimental-features = [
          "nix-command"
          "flakes"
          "impure-derivations"
          "pipe-operators"
        ];
        trusted-users = [
          "root"
          "@wheel"
        ];
        substituters = [
          "https://cache.numtide.com"
        ]
        ++ optionals config.mesh.nebula.enable [
          "https://cache.esper.ejo"
        ];
        trusted-public-keys = [
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        ]
        ++ optionals config.mesh.nebula.enable [
          "cache.unlsycn.com-1:beAofQCYfkbHnku0lL7kKzAc1ZCMA4NC3GWqcp5lsio="
        ];
      };
      extraOptions = ''
        fallback = true
        builders-use-substitutes = true
      '';
      gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than 7d";
      };
    };
    systemd.services.nix-daemon = {
      environment = {
        TMPDIR = "/var/cache/nix";
      };
      serviceConfig = {
        CacheDirectory = "nix";
      };
    };
    environment.variables.NIX_REMOTE = "daemon";

    # https://github.com/NixOS/nix/issues/10202
    systemd.tmpfiles.settings."root-gitconfig"."/root/.gitconfig".L.argument =
      let
        home = config.users.users.${user}.home;
      in
      pkgs.writeText "root-gitconfig" ''
        [safe]
          directory = ${home}/.nix
          directory = ${home}/.cache/nix/tarball-cache
      ''
      |> toString;
  };
}
