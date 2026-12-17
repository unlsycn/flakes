{
  config,
  lib,
  pkgs,
  user,
  topology,
  ...
}:
with lib;
{
  config = mkIf config.host.enable {
    nix = {
      package = pkgs.nix-dram;
      settings =
        let
          cache = topology.services.cache or null;
          useCache = config.mesh.internal.enable && cache != null && cache.endpoints ? internal;
        in
        {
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
          ++ optional useCache cache.endpoints.internal.url;
          trusted-public-keys = [
            "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
          ]
          ++ optionals useCache cache.publicKeys;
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
