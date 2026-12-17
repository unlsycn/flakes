{ lib, mkIdentityTool, ... }:
with lib;
{
  perSystem = { pkgs, inputs', ... }: {
    apps.update-cryonet-certs = {
      type = "app";
      program = getExe (
        mkIdentityTool pkgs "update-cryonet-certs" ./certs.py [ inputs'.cryonet.packages.default ]
      );
      meta.description = "Verify and renew the Internal node certificates";
    };
  };
}
