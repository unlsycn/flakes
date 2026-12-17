{
  config,
  lib,
  meshLib,
  networks,
  ...
}:
with lib;
let
  sites =
    config.mesh.services
    |> attrValues
    |> filter (svc: meshLib.servesHttp svc && meshLib.isExposed svc)
    |> concatMap (
      svc:
      svc.endpoints
      |> mapAttrsToList (
        plane: ep:
        let
          redirect = svc.singleDomain && plane == "internal";
          canonical = svc.singleDomain && plane == "tailnet";
          addresses =
            if plane == "public" then
              [
                "0.0.0.0"
                "::"
              ]
            else
              ep.target.addresses ++ optionals canonical svc.endpoints.internal.target.addresses;
        in
        {
          name = ep.host;
          issuer = if plane == "internal" then "internal" else "acme";
          listenAddresses = addresses |> map (ip: if hasInfix ":" ip then "[${ip}]" else ip);
          settings =
            if redirect then
              {
                globalRedirect = svc.endpoints.tailnet.host;
              }
            else
              {
                # Delay validation and merging until the final nginx location.
                locations =
                  svc.http.locations
                  |> mapAttrs (
                    _: location: _:
                    location
                  );
                extraConfig =
                  optionalString (plane != "public")
                    "if ($deny_${if canonical then "both" else plane}) { return 403; }\n"
                  + svc.http.extraConfig;
              };
        }
      )
    );
in
{
  imports = [ ./options.nix ];

  config = mkIf (sites != [ ]) {
    assertions = [
      {
        assertion = sites |> map (site: toLower site.name) |> allUnique;
        message = "HTTP endpoints must have unique hostnames on this instance.";
      }
    ];
    security.serviceCertificates =
      sites
      |> map (
        site:
        nameValuePair site.name {
          inherit (site) issuer;
        }
      )
      |> listToAttrs;

    # Exact listeners need the local addresses, including completed IPv6 DAD.
    systemd.services.nginx = mkIf config.boot.isNspawnContainer {
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
    };

    services.nginx = {
      enable = true;
      recommendedProxySettings = true;
      recommendedTlsSettings = mkDefault true;

      appendHttpConfig =
        let
          internal = meshLib.prefixes networks "internal";
          tailnet = meshLib.prefixes networks "tailnet";
        in
        {
          inherit internal tailnet;
          both = internal ++ tailnet;
        }
        |> mapAttrsToList (
          policy: sources: ''
            geo $realip_remote_addr $deny_${policy} {
              default 1;
              ${sources |> map (prefix: "${prefix} 0;") |> concatStringsSep "\n"}
            }
          ''
        )
        |> concatStringsSep "\n";

      virtualHosts = {
        mesh-default = {
          serverName = "_";
          default = true;
          rejectSSL = true;
          listenAddresses = sites |> concatMap (site: site.listenAddresses) |> unique;
          extraConfig = "return 444;";
        };
      }
      // (
        sites
        |> map (
          site:
          let
            cert = config.security.serviceCertificates.${site.name};
          in
          nameValuePair site.name (
            site.settings
            // {
              inherit (site) listenAddresses;
              forceSSL = true;
              redirectCode = 308;
              sslCertificate = cert.certificateFile;
              sslCertificateKey = cert.keyFile;
            }
          )
        )
        |> listToAttrs
      );
    };
  };
}
