{ config, lib, ... }:
with lib;
let
  needsAcmeDns01 =
    config.services.nginx.enable
    && (config.services.nginx.virtualHosts |> attrValues |> any (v: v.enableACME));
in
{
  security = {
    pki.certificateFiles = [ ./root-ca.crt ];
    acme = mkIf needsAcmeDns01 {
      acceptTerms = true;
      defaults = {
        email = "unlsycn@unlsycn.com";
        dnsProvider = "cloudflare";
        dnsResolver = mkDefault "1.1.1.1:53";
        environmentFile = config.sops.secrets.dns-env.path;
      };
    };
  };

  sops.secrets.dns-env = mkIf needsAcmeDns01 {
    sopsFile = ./dns.env;
    format = "dotenv";
  };
}
