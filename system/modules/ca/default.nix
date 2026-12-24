{
  config,
  lib,
  managedContainers,
  pkgs,
  ...
}:
with lib;
let
  host = config;
  domains =
    issuer: instance:
    instance.security.serviceCertificates |> filterAttrs (_: cert: cert.issuer == issuer) |> attrNames;
  internal = domains "internal" config;
  local = domains "acme" config;
  guests =
    managedContainers
    |> mapAttrs (_: c: domains "acme" c.config)
    |> filterAttrs (_: names: names != [ ]);
  managed = (local ++ concatLists (attrValues guests)) |> unique;
  prepare = names: names |> map (domain: "acme-${domain}.service");
  nginx = config.services.nginx;
in
{
  imports = [ ./options.nix ];

  options.containers = mkOption {
    type = types.attrsOf (
      types.submodule (
        { config, ... }: {
          config.bindMounts = mkIf config.managed (
            domains "acme" config.config
            |> map (
              name:
              nameValuePair "/run/tls/${name}" {
                hostPath = host.security.acme.certs.${name}.directory;
                isReadOnly = true;
              }
            )
            |> listToAttrs
          );
        }
      )
    );
  };

  config = mkMerge [
    (mkIf (config.host.enable || config.boot.isNspawnContainer) {
      security.pki.certificateFiles = [ ./root-ca.crt ];
      # Bun looks here by default, including when embedded in OMP.
      environment.etc."ssl/cert.pem".source = config.security.pki.caBundle;
    })

    (mkIf (config.security.serviceCertificates != { } || managed != [ ]) {
      users.groups.mesh-tls.gid = 54803;
      sops.secrets =
        internal
        |> map (
          name:
          nameValuePair "tls/${name}" {
            sopsFile = ./_generated + "/${name}.key";
            format = "binary";
            group = "mesh-tls";
            mode = "0440";
            reloadUnits = optional nginx.enable "nginx.service";
          }
        )
        |> listToAttrs;
      users.users.${nginx.user}.extraGroups = mkIf nginx.enable [ "mesh-tls" ];
      systemd.services.nginx = mkIf nginx.enable (
        let
          dependencies =
            optionals config.host.enable (prepare local)
            ++ optional (config.sops.useSystemdActivation && internal != [ ]) "sops-install-secrets.service";
        in
        {
          after = dependencies;
          requires = dependencies;
        }
      );
    })

    (mkIf (config.host.enable && managed != [ ]) {
      security.acme = {
        acceptTerms = true;
        defaults = {
          email = "unlsycn@unlsycn.com";
          dnsProvider = "cloudflare";
          # MagicDNS returns NOTIMP for SOA queries on Tailnet service names.
          dnsResolver = mkDefault "1.1.1.1:53";
          environmentFile = config.sops.secrets.dns-env.path;
        };
        certs =
          managed
          |> flip genAttrs (name: {
            group = "mesh-tls";
            reloadServices = optional (nginx.enable && elem name local) "nginx.service";
            postRun =
              let
                systemctl = getExe' pkgs.systemd "systemctl";
              in
              guests
              |> filterAttrs (
                guest: names: elem name names && managedContainers.${guest}.config.services.nginx.enable
              )
              |> attrNames
              |> concatMapStringsSep "\n" (guest: ''
                if ${systemctl} is-active --quiet container@${guest}.service; then
                  ${systemctl} -M ${guest} reload nginx.service
                fi
              '');
          });
      };
      sops.secrets.dns-env = {
        sopsFile = ./dns.env;
        format = "dotenv";
      };
      systemd.services = mkMerge [
        (
          guests
          |> mapAttrs' (
            name: names:
            nameValuePair "container@${name}" {
              requires = prepare names;
              after = prepare names;
            }
          )
        )
        (
          managed
          |> map (name: "acme-order-renew-${name}")
          |> flip genAttrs (_: {
            # Retry transient 404s when fetching a newly issued certificate.
            # https://github.com/go-acme/lego/issues/3254
            environment.LEGO_EXPERIMENTAL_NOT_FOUND_RETRY = "true";
          })
        )
      ];
    })
  ];
}
