{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.programs.codex;
  gateway = config.programs.llm-cli.gateway;
  statusLine =
    usage:
    [
      "model-with-reasoning"
      "context-remaining"
    ]
    ++ usage
    ++ [
      "task-progress"
      "git-branch"
      "current-dir"
      "thread-name"
    ];
in
{
  config = mkIf cfg.enable {
    programs.codex = mkMerge [
      {
        # Plain codex defaults to the subscription for new threads.
        settings = cfg.profiles.subscription;
        profiles.subscription = {
          model_provider = "openai";
          forced_login_method = "chatgpt";
          tui.status_line = statusLine [
            "five-hour-limit"
            "weekly-limit"
          ];
        };
      }

      (mkIf (gateway.apiKeyFile != null) {
        # Plain codex resume needs the saved provider even without --profile.
        settings.model_providers.senesperejo = {
          name = "senesperejo";
          base_url = "${gateway.url}/v1";
          wire_api = "responses";
          auth = {
            command = getExe' pkgs.coreutils "cat";
            args = [ gateway.apiKeyFile ];
          };
        };
        profiles.senesperejo = {
          model_provider = "senesperejo";
          tui.status_line = statusLine [
            "total-input-tokens"
            "total-output-tokens"
          ];
        };
      })
    ];

    # Home Manager's recursive merge retains the old env_key alongside auth.
    home.activation.migrateCodexGatewayAuth =
      let
        codexHome = config.home.sessionVariables.CODEX_HOME or "${config.home.homeDirectory}/.codex";
        jaq = getExe pkgs.jaq;
      in
      mkIf (cfg.mutableSettings && cfg.settings ? model_providers.senesperejo.auth) (
        hm.dag.entryAfter [ "codexMutableSettings" ] ''
          (
            file=${escapeShellArg "${codexHome}/config.toml"}
            if [[ -f "$file" ]] && ${jaq} --from toml -e \
              '.model_providers.senesperejo.env_key != null' "$file" >/dev/null; then
              run ${jaq} --from toml --to toml -i 'del(.model_providers.senesperejo.env_key)' \
                "$(${getExe' pkgs.coreutils "realpath"} -- "$file")"
            fi
          )
        ''
      );

    home.packages =
      cfg.profiles
      |> mapAttrsToList (
        name: _:
        pkgs.writeShellScriptBin "codex-${name}" ''
          exec ${getExe cfg.package} --profile ${escapeShellArg name} "$@"
        ''
      );
  };
}
