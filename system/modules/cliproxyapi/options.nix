{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
with lib;
let
  topConfig = config;
  cfg = config.services.cliproxyapi;
  yamlType = (pkgs.formats.yaml { }).type;
in
{
  options.services.cliproxyapi = {
    catalogPath = mkOption {
      type = types.path;
      readOnly = true;
      default = "${inputs.cliproxyapi-models}/models.json";
      description = "Path to the CPA OAuth model catalog (`models.json`).";
    };

    models = mkOption {
      type = types.attrsOf (
        types.submodule (
          { name, ... }:
          {
            freeformType = yamlType;
            options.upstream = mkOption {
              type = types.str;
              default = name;
              description = "Default upstream model name; emitted with `alias` when differing from the attribute name.";
            };
          }
        )
      );
      default = { };
      description = "CPA model definitions initialized from `pkgs.llmModels`, overridable for local routing.";
    };

    protocols = mkOption {
      type = types.attrsOf (
        types.submodule {
          options = {
            section = mkOption {
              type = types.str;
              description = "Top-level CPA settings section name (e.g. `claude-api-key`).";
            };

            baseUrlPath = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Path segment appended to provider base URLs when required.";
            };

            disable = mkOption {
              type = yamlType;
              default = {
                excluded-models = [ "*" ];
              };
              description = "Section-specific disable fragment merged when `provider.enable = false`.";
            };

            render = mkOption {
              type = types.functionTo (types.functionTo (types.functionTo yamlType));
              default =
                _: provider: _:
                {
                  api-key._secret = provider.apiKeyPath;
                }
                // optionalAttrs (provider.resolvedHeaders != { }) {
                  headers = provider.resolvedHeaders;
                };
              description = "Projects `(name, provider, endpoint)` into protocol-specific CPA entry fields.";
            };
          };
        }
      );
      default = { };
      description = "Mapping from short protocol keys to CPA settings sections.";
    };

    providers =
      let
        endpoint =
          { config, ... }:
          {
            options = {
              models = mkOption {
                type = types.coercedTo (types.listOf types.str) (ids: genAttrs ids (_: null)) (
                  types.attrsOf (types.nullOr types.str)
                );
                default = { };
                description = "List of model IDs, or `clientId = upstream` overrides.";
              };

              renderedModels = mkOption {
                type = types.listOf yamlType;
                readOnly = true;
                internal = true;
                default =
                  config.models
                  |> mapAttrsToList (
                    id: upstreamOverride:
                    let
                      base = cfg.models.${id} or { upstream = id; };
                      upstream = if upstreamOverride != null then upstreamOverride else base.upstream;
                    in
                    removeAttrs base [ "upstream" ]
                    // {
                      name = upstream;
                    }
                    // optionalAttrs (upstream != id) {
                      alias = id;
                    }
                  );
              };
            };
          };
      in
      mkOption {
        type = types.attrsOf (
          types.submodule (
            { name, config, ... }:
            {
              options = {
                baseUrl = mkOption {
                  type = types.nullOr types.str;
                  default = null;
                  description = "Static upstream base URL; when null, read from `cliproxyapi-<provider>-base-url`.";
                };

                priority = mkOption {
                  type = types.int;
                  default = 50;
                };

                headers = mkOption {
                  type = yamlType;
                  default = { };
                  description = "Extra upstream request headers.";
                };

                secretHeaders = mkOption {
                  type = types.attrsOf types.str;
                  default = { };
                  description = "Sops-backed upstream headers (`Header = \"<suffix>\"` -> `cliproxyapi-<provider>-<suffix>`).";
                };

                enable = mkOption {
                  type = types.bool;
                  default = true;
                  description = "Whether this provider takes part in routing.";
                };

                claude = mkOption {
                  type = types.submodule endpoint;
                  default = { };
                };

                codex = mkOption {
                  type = types.submodule endpoint;
                  default = { };
                };

                gemini = mkOption {
                  type = types.submodule endpoint;
                  default = { };
                };

                openai = mkOption {
                  type = types.submodule [
                    endpoint
                    {
                      options.support-prompt-cache-key = mkOption {
                        type = types.bool;
                        default = false;
                      };
                    }
                  ];
                  default = { };
                };

                apiKeyPath = mkOption {
                  type = types.str;
                  readOnly = true;
                  internal = true;
                  default = topConfig.sops.secrets."cliproxyapi-${name}-api-key".path;
                };

                resolvedHeaders = mkOption {
                  type = yamlType;
                  readOnly = true;
                  internal = true;
                  default =
                    config.headers
                    // mapAttrs (_: suffix: {
                      _secret = topConfig.sops.secrets."cliproxyapi-${name}-${suffix}".path;
                    }) config.secretHeaders;
                };

                secretKeys = mkOption {
                  type = types.listOf types.str;
                  readOnly = true;
                  internal = true;
                  default = [
                    "${name}-api-key"
                  ]
                  ++ optional (config.baseUrl == null) "${name}-base-url"
                  ++ map (suffix: "${name}-${suffix}") (attrValues config.secretHeaders);
                };
              };
            }
          )
        );
        default = { };
      };

    oauth =
      let
        oauthCatalog = importJSON cfg.catalogPath;
      in
      mkOption {
        type = types.attrsOf (
          types.submodule (
            { name, config, ... }:
            {
              options = {
                enable = mkOption {
                  type = types.bool;
                  default = true;
                  description = "Whether this OAuth provider takes part in routing.";
                };

                catalogKeys = mkOption {
                  type = types.listOf types.str;
                  default =
                    {
                      codex = [
                        "codex-free"
                        "codex-plus"
                        "codex-pro"
                        "codex-team"
                      ];
                    }
                    .${name} or [ name ];
                  description = "Top-level keys in `models.json` supplying candidate model IDs.";
                };

                models = mkOption {
                  type = types.coercedTo (types.listOf types.str) (ids: genAttrs ids id) (types.attrsOf types.str);
                  default = { };
                  description = "Allowlist of catalog model IDs, or `alias = upstreamId` map.";
                };

                settings = mkOption {
                  type = yamlType;
                  default = { };
                  description = "Provider-specific settings emitted under `oauth.providers.<name>`.";
                };

                excludedModels = mkOption {
                  type = types.listOf types.str;
                  readOnly = true;
                  internal = true;
                  default =
                    if !config.enable then
                      [ "*" ]
                    else
                      let
                        enabled = config.models |> attrValues |> unique;
                      in
                      config.catalogKeys
                      |> concatMap (k: map (model: model.id) oauthCatalog.${k})
                      |> unique
                      |> filter (id: !(elem id enabled));
                };

                modelAliases = mkOption {
                  type = types.listOf yamlType;
                  readOnly = true;
                  internal = true;
                  default =
                    if !config.enable then
                      [ ]
                    else
                      config.models
                      |> filterAttrs (alias: upstream: upstream != alias)
                      |> mapAttrsToList (
                        alias: name: {
                          inherit name alias;
                          force-mapping = true;
                        }
                      );
                };
              };
            }
          )
        );
        default = { };
      };
  };
}
