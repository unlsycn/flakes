{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.services.cliproxyapi;
in
{
  imports = [
    ./options.nix
    ./providers.nix
  ];

  config = mkIf cfg.enable {
    services.cliproxyapi = {
      models =
        pkgs.llmModels
        |> mapAttrs (
          _: model:
          {
            thinking = mkDefault (
              {
                levels = optional model.zeroAllowed "none" ++ model.efforts;
              }
              // optionalAttrs model.zeroAllowed { zero-allowed = true; }
            );
          }
          // optionalAttrs (model.inputModalities != null) {
            input-modalities = mkDefault model.inputModalities;
          }
        );

      protocols = {
        claude.section = "claude-api-key";
        codex = {
          section = "codex-api-key";
          baseUrlPath = "v1";
        };
        gemini.section = "gemini-api-key";
        openai = {
          section = "openai-compatibility";
          baseUrlPath = "v1";
          disable = {
            disabled = true;
          };
          render = name: provider: endpoint: {
            inherit name;
            inherit (endpoint) support-prompt-cache-key;
            headers = {
              "User-Agent" = "$User-Agent";
              Originator = "$originator";
              X-Codex-Window-Id = "$x-codex-window-id";
              X-Codex-Turn-Metadata = "$x-codex-turn-metadata";
              X-Codex-Installation-Id = "$x-codex-installation-id";
            }
            // provider.resolvedHeaders;
            api-key-entries = [ { api-key._secret = provider.apiKeyPath; } ];
          };
        };
      };

      settings = mkMerge [
        {
          host = "127.0.0.1";
          port = 8317;
          api-keys = [
            {
              _secret = config.sops.secrets.cliproxyapi-client-key.path;
            }
          ];
          remote-management = {
            allow-remote = false;
            secret-key = "";
            disable-control-panel = true;
          };
          routing = {
            strategy = "fill-first";
            session-affinity = true;
          };
          passthrough-headers = true;
          codex = {
            optimize-multi-agent-v2 = true;
            stream-bootstrap-buffering = true;
          };
        }

        (
          cfg.protocols
          |> mapAttrs' (
            protoName: proto:
            nameValuePair proto.section (
              cfg.providers
              |> filterAttrs (_: provider: provider.${protoName}.models != { })
              |> mapAttrsToList (
                name: provider:
                let
                  endpoint = provider.${protoName};
                in
                {
                  inherit (provider) priority;
                  models = endpoint.renderedModels;
                  base-url =
                    if provider.baseUrl != null then
                      if proto.baseUrlPath == null then provider.baseUrl else "${provider.baseUrl}/${proto.baseUrlPath}"
                    else
                      {
                        _secret =
                          if proto.baseUrlPath == null then
                            config.sops.secrets."cliproxyapi-${name}-base-url".path
                          else
                            config.sops.templates."cliproxyapi-${name}-base-url-${proto.baseUrlPath}".path;
                      };
                }
                // proto.render name provider endpoint
                // optionalAttrs (!provider.enable) proto.disable
              )
            )
          )
        )

        (optionalAttrs (cfg.oauth != { }) {
          models.catalog = cfg.catalogPath;
          oauth =
            let
              modelAliases =
                cfg.oauth
                |> filterAttrs (_: oauth: oauth.modelAliases != [ ])
                |> mapAttrs (_: oauth: oauth.modelAliases);
              providerSettings =
                cfg.oauth |> filterAttrs (_: oauth: oauth.settings != { }) |> mapAttrs (_: oauth: oauth.settings);
            in
            {
              auth-dir = mkIf config.environment.persistence."/persist".enable (
                mkDefault "/var/lib/cliproxyapi/auth"
              );
              # OAuth has no allowlist: exclude every catalog model not inventoried
              # in `oauth.<name>.models` so catalog refreshes cannot add any.
              excluded-models = cfg.oauth |> mapAttrs (_: oauth: oauth.excludedModels);
            }
            // optionalAttrs (modelAliases != { }) { model-alias = modelAliases; }
            // optionalAttrs (providerSettings != { }) { providers = providerSettings; };
        })
      ];
    };

    environment.persistence."/persist".directories = mkIf (cfg.oauth != { }) [
      {
        directory = cfg.settings.oauth.auth-dir;
        inherit (cfg) user group;
        mode = "0700";
      }
    ];

    systemd.services.cliproxyapi = mkIf config.sops.useSystemdActivation {
      requires = [ "sops-install-secrets.service" ];
      after = [ "sops-install-secrets.service" ];
    };

    sops.secrets =
      ([ "client-key" ] ++ (cfg.providers |> attrValues |> concatMap (p: p.secretKeys)))
      |> map (
        key:
        nameValuePair "cliproxyapi-${key}" {
          sopsFile = if key == "client-key" then ./client.yaml else ./secrets.yaml;
          inherit key;
          restartUnits = [ "cliproxyapi.service" ];
        }
      )
      |> listToAttrs;

    sops.templates =
      cfg.providers
      |> filterAttrs (_: provider: provider.baseUrl == null)
      |> mapAttrsToList (
        name: provider:
        cfg.protocols
        |> filterAttrs (protoName: proto: proto.baseUrlPath != null && provider.${protoName}.models != { })
        |> mapAttrsToList (_: proto: proto.baseUrlPath)
        |> unique
        |> map (
          path:
          nameValuePair "cliproxyapi-${name}-base-url-${path}" {
            content = "${config.sops.placeholder."cliproxyapi-${name}-base-url"}/${path}";
          }
        )
      )
      |> concatLists
      |> listToAttrs;

    assertions = [
      {
        assertion = (cfg.providers != { }) || (cfg.oauth != { });
        message = "services.cliproxyapi must define at least one upstream provider or oauth entry.";
      }
    ];

    mesh.services.llm = {
      http = {
        internalPort = cfg.settings.port;
        extraConfig = ''
          client_max_body_size 128m;
          proxy_buffering off;
          proxy_read_timeout 1800s;
          proxy_send_timeout 60s;
        '';
      };
      exposure = {
        internal = mkDefault true;
        tailnet = mkDefault true;
      };
    };
  };
}
