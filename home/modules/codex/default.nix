{
  config,
  lib,
  pkgs,
  inputs',
  ...
}:
with lib;
let
  cfg = config.programs.codex;
  llmCfg = config.programs.llm-cli;
  model = "gpt-6.3-astra";
  effort = "xhigh";
  maxContext = 640000;
in
{
  imports = [ ./providers.nix ];

  config = mkIf cfg.enable {
    programs.codex = {
      package = inputs'.llm-agents.packages.codex;
      mutableSettings = true;
      hooks = mkIf llmCfg.humanize.enable pkgs.humanize.codexHooksFile;
      settings = {
        inherit model;
        review_model = model;
        model_reasoning_effort = effort;
        plan_mode_reasoning_effort = effort;
        model_context_window = maxContext;
        model_auto_compact_token_limit = maxContext * 9 / 10;

        check_for_update_on_startup = false;
        notice.hide_rate_limit_model_nudge = true;
        project_doc_fallback_filenames = llmCfg.projectInstructions |> remove "AGENTS.md";

        features = {
          hooks = llmCfg.humanize.enable;
          # Profile network rules require the proxy when network access is enabled.
          network_proxy = true;
        };

        tui = {
          copy_on_select = "always";
          status_line = mkMerge [
            (mkBefore [
              "model-with-reasoning"
              "context-remaining"
            ])
            (mkAfter [
              "task-progress"
              "git-branch"
              "current-dir"
              "thread-name"
            ])
          ];
        };

        approval_policy = "on-request";
        default_permissions = "default";
        permissions = {
          default.filesystem = {
            ":minimal" = "read";
            ":workspace_roots" = {
              "." = "read";
              ".private" = "none";
              ".env" = "none";
            };
          };

          yolo = {
            extends = "default";
            filesystem.":workspace_roots"."." = "write";
            network = {
              enabled = true;
              mode = "full";
              domains."*" = "allow";
              allow_local_binding = false;
            };
          };
        };
      };
    };

    home.packages = optional pkgs.stdenv.hostPlatform.isLinux pkgs.bubblewrap;

    home.file =
      [
        (
          llmCfg.commands
          |> mapAttrs (
            name: cmd:
            pkgs.writeTextDir "SKILL.md" ''
              ---
              name: ${builtins.toJSON name}
              description: ${builtins.toJSON cmd.description}
              ---

              ${cmd.prompt}
            ''
          )
        )
        llmCfg.skills
        llmCfg.codexSkills
      ]
      |> mergeAttrsList
      |> mapAttrs' (name: source: nameValuePair ".agents/skills/${name}" { inherit source; });

    xdg.configFile."humanize/config.json" = mkIf llmCfg.humanize.enable {
      source =
        {
          bitlesson_model = cfg.settings.model;
          codex_model = cfg.settings.model;
          codex_effort = cfg.settings.model_reasoning_effort;
        }
        // optionalAttrs (!config.programs.claude-code.enable) {
          provider_mode = "codex-only";
        }
        |> (pkgs.formats.json { }).generate "humanize-config.json";
    };

    home.persistence."/persist".directories = [ ".config/codex" ];
  };
}
