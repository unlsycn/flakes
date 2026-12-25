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

        features.hooks = llmCfg.humanize.enable;

        tui.copy_on_select = "always";

        approval_policy = "on-request";
        # Codex carries default deny rules into --yolo sessions on resume and /side.
        default_permissions = "reader";
        permissions = {
          reader.filesystem = {
            ":minimal" = "read";
            ":workspace_roots"."." = "read";
          };

          protected = {
            extends = "reader";
            filesystem.":workspace_roots" = {
              ".private" = "none";
              ".env" = "none";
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
