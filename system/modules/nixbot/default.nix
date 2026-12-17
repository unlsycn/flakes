{
  config,
  inputs,
  lib,
  ...
}:
with lib;
let
  cfg = config.services.nixbot;
in
{
  imports = [ inputs.nixbot.nixosModules.nixbot ];

  config = mkIf cfg.enable {
    services.nixbot = {
      domain = config.mesh.services.build.endpoints.tailnet.host;
      admins = [ "github:unlsycn" ];
      statusContextPrefix = "nixbot";
      useHTTPS = true;
      webhookBaseUrl = "https://${config.mesh.services.webhook.public.domain}/";
      nginx.enable = false;
      github = {
        enable = true;
        # Bootstrap existing projects once; subsequent enablement lives in the database.
        topic = "buildbot-unlsycn";
        appId = 2802083;
        oauthId = "Iv23livwH5gqKRzhSokO";
        appSecretKeyFile = config.sops.secrets."nixbot-github-app-secret-key".path;
        webhookSecretFile = config.sops.secrets."nixbot-github-webhook-secret".path;
        oauthSecretFile = config.sops.secrets."nixbot-github-oauth-secret".path;
      };
    };

    # With upstream nginx disabled the socket defaults to a wildcard TCP listener.
    systemd.sockets.nixbot.socketConfig.ListenStream = mkForce "127.0.0.1:${toString cfg.port}";
    systemd.services.nixbot = mkIf config.sops.useSystemdActivation {
      requires = [ "sops-install-secrets.service" ];
      after = [ "sops-install-secrets.service" ];
    };

    environment.persistence."/persist".directories = [
      {
        directory = "/var/lib/nixbot";
        user = "nixbot";
        group = "nixbot";
        mode = "0700";
      }
    ];

    # Only GitHub App deliveries are public; the CI UI stays on the mesh.
    mesh.services.webhook = {
      exposure.public = true;
      public.domain = "webhook.unlsycn.com";
      http.locations = {
        "= /webhooks/github" = {
          proxyPass = "http://127.0.0.1:${toString cfg.port}";
          extraConfig = ''
            client_max_body_size 25m;
            proxy_read_timeout 120s;
          '';
        };
        "/".return = "404";
      };
    };

    mesh.services.build = {
      singleDomain = true;
      project = base: base // { singleDomain = true; };
      exposure = {
        internal = true;
        tailnet = true;
      };
      http = {
        internalPort = cfg.port;
        internalAddress = "127.0.0.1";
        locations."/" = {
          proxyPass = "http://127.0.0.1:${toString cfg.port}";
          extraConfig = ''
            client_max_body_size 25m;
            proxy_connect_timeout 120s;
            proxy_send_timeout 120s;
            proxy_read_timeout 3600s;
            proxy_buffering off;
          '';
        };
      };
    };

    sops.secrets = {
      "nixbot-github-app-secret-key" = {
        sopsFile = ./github-app.pem;
        format = "binary";
      };
      "nixbot-github-webhook-secret".sopsFile = ./nixbot.yaml;
      "nixbot-github-oauth-secret".sopsFile = ./nixbot.yaml;
    };
  };
}
