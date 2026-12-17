{ config, lib, ... }:
with lib;
let
  system = config;
in
{
  options.security.serviceCertificates = mkOption {
    default = { };
    type = types.attrsOf (
      types.submodule (
        { name, config, ... }:
        let
          internal = config.issuer == "internal";
          directory =
            if system.host.enable then system.security.acme.certs.${name}.directory else "/run/tls/${name}";
        in
        {
          options = {
            issuer = mkOption {
              type = types.enum [
                "internal"
                "acme"
              ];
            };
            certificateFile = mkOption {
              type = types.path;
              readOnly = true;
              default = if internal then ./_generated + "/${name}.crt" else "${directory}/fullchain.pem";
            };
            keyFile = mkOption {
              type = types.path;
              readOnly = true;
              default = if internal then system.sops.secrets."tls/${name}".path else "${directory}/key.pem";
            };
          };
        }
      )
    );
  };
}
