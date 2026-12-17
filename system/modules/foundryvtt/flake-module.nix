{ lib, ... }:
with lib;
{
  perSystem = { pkgs, ... }: {
    apps.seed-foundryvtt-zip = {
      type = "app";
      program = getExe (pkgs.callPackage ./seed-foundryvtt-zip.nix { });
      meta.description = "Seed a FoundryVTT release zip into the nix store";
    };
  };
}
