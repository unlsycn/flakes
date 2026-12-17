{ lib, mkIdentityTool, ... }:
with lib;
{
  perSystem = { pkgs, ... }: {
    apps.update-internal-tls-certs = {
      type = "app";
      program = getExe (mkIdentityTool pkgs "update-internal-tls-certs" ./certs.py [ pkgs.openssl ]);
      meta.description = "Issue and verify per-domain TLS certificates for Internal services";
    };
  };
}
