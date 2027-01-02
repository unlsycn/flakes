{
  config,
  lib,
  pkgs,
  inputs',
  ...
}:
with lib;
let
  cfg = config.programs.omp;
  llmCfg = config.programs.llm-cli;
  fcitx5Enabled = config.i18n.inputMethod.enable && config.i18n.inputMethod.type == "fcitx5";
  yaml = pkgs.formats.yaml { };
in
{
  imports = [ ./models.nix ];

  options.programs.omp = {
    enable = mkEnableOption "OMP coding agent";

    package = mkOption {
      type = types.package;
      default = pkgs.patchOmp inputs'.llm-agents.packages.omp;
      description = "OMP package to install.";
    };

    finalPackage = mkOption {
      type = types.package;
      readOnly = true;
      description = "Wrapped OMP package actually installed on PATH.";
    };

    settings = mkOption {
      type = yaml.type;
      default = { };
      description = "Settings merged into ~/.omp/agent/config.yml.";
    };

    models = mkOption {
      type = yaml.type;
      default = { };
      description = "Model configuration merged into ~/.omp/agent/models.yml.";
    };
  };

  config = mkIf cfg.enable {
    programs.omp.finalPackage = pkgs.symlinkJoin {
      name = "omp-${cfg.package.version}-browser";
      paths = [ cfg.package ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/${cfg.package.meta.mainProgram} \
          --set-default PUPPETEER_EXECUTABLE_PATH ${getExe' pkgs.chromium "chromium"} \
          --suffix PATH : ${
            makeBinPath [
              pkgs.python3
              pkgs.ffmpeg-headless
            ]
          }
      '';
      inherit (cfg.package) meta;
    };

    home.packages = [ cfg.finalPackage ];

    programs.omp.settings = {
      defaultThinkingLevel = "xhigh";
      omitThinking = false;
      steeringMode = "all";
      btw.inject = true;
      input = {
        confirmExit = "double";
        continueShortcuts = [ "." ];
      };
      paste.largeMenuThreshold = 0;
      spelling.autocomplete = "off";

      tools = {
        approvalMode = "write";
        textToolCalls = false;
        outputMaxColumns = 1536;
        artifactMaxBytes = 64;
      };
      secrets.enabled = "auto";
      eval.tools.enabled = true;
      bashInterceptor.enabled = true;
      bash = {
        patterns = map (cmd: {
          match = cmd;
          approval = "allow";
        }) llmCfg.allowedBashCommands;
        allowCompoundCommands = true;
        direnv = "auto";
        direnvLoadTimeoutMs = 120000;
      };

      task = {
        perCallModel = "on";
        enableEffort = true;
        showResolvedModelBadge = true;
        enableLsp = true;
        isolation.enabled = true;
      };
      todo.midRunNudges = "backoff";
      advisor.reviewMode = "agent-end";

      checkpoint.enabled = true;
      recap.enabled = false;
      compaction = {
        asyncEnabled = true;
        thresholdPercent = 60;
        thresholdTokens = -1;
        modelThresholdsEnabled = false;
        methodOrder = [
          "remote"
          "handoff"
          "shake"
          "soft"
        ];
        idleEnabled = true;
        idleMethodOrder = [ "shake" ];
        spotlightTargetTokens = 128000;
        dropUseless = true;
        supersedeReads = true;
      };
      gc = {
        stale = true;
        strip = true;
      };

      startup.checkUpdate = false;
      marketplace.autoUpdate = "off";
      telemetry.otlpExportEnabled = false;

      # An explicit chain avoids web/public retrying blocked search engines.
      providers.webSearchTimeoutSeconds = 30;
      modelRoles.web = "web/exa";
      retry.fallbackChains.web = [
        "web/firecrawl"
        "web/parallel"
      ];
      github.enabled = true;
      browser.webkit = false;
      images.noAutoResize = true;

      astGrep.enabled = true;
      lsp = {
        formatOnWrite = true;
        diagnosticsOnEdit = true;
      };
      edit = {
        mode = "sloppy";
        modelVariants."gpt-" = "apply_patch";
      };
      read = {
        renderMarkdown = true;
        summarize = {
          minTotalLines = 200;
          minBodyLines = 8;
        };
      };

      error.notify = "on";
      terminal.showProgress = true;
      theme = {
        dark = "dark-catppuccin";
        light = "light-catppuccin";
      };
      symbolPreset = "nerd";
      statusLine = {
        preset = "custom";
        leftSegments = [
          "pi"
          "vim"
          "hostname"
          "model"
          "mode"
          "path"
          "git"
          "pr"
          "subagents"
        ];
        rightSegments = [
          "session_name"
          "token_rate"
          "cache"
          "cache_hit"
          "usage"
          "cost"
          "context_pct"
          "context_total"
          "time_spent"
        ];
        segmentOptions.path.maxLength = 60;
        separator = "powerline-thin";
        compactThinkingLevel = true;
        transparent = true;
        sessionAccent = true;
        showHookStatus = true;
      };
      composer = {
        shape = "band";
        predictions = false;
        recallClearedDrafts = true;
      };
      extensionRenderers.transcriptPresenters = true;
      display = {
        shimmer = "classic";
        subagentLivePreview = true;
        usage.items = [
          "turn.time"
          "turn.tokens"
          "turn.cost"
        ];
        cacheMissMarker = true;
      };
      tui = {
        codeFrame = true;
        showLinkUrl = false;
        reactions = false;
        mouse = false;
        resizeScrollback = "rebuild";
        vimMode = fcitx5Enabled;
      };
    };

    home.file = mkMerge [
      (
        llmCfg.skills
        |> mapAttrs' (
          name: skill:
          nameValuePair ".omp/agent/skills/${name}" {
            source = skill;
          }
        )
      )
      (
        llmCfg.commands
        |> mapAttrs' (
          name: cmd:
          nameValuePair ".omp/agent/prompts/${name}.md" {
            text = cmd.markdown;
          }
        )
      )
      # The gcm alias drives print mode with `/commit-message`; expose the
      # commit-message skill as a prompt template so the name expands.
      (optionalAttrs (llmCfg.skills ? commit-message) {
        ".omp/agent/prompts/commit-message.md".source = "${llmCfg.skills.commit-message}/SKILL.md";
      })
      (mkIf fcitx5Enabled {
        ".omp/agent/extensions/vim-fcitx5.ts".source = ./extensions/vim-fcitx5.ts;
      })
      {
        ".omp/agent/extensions/collapse-turn.ts".source = ./extensions/collapse-turn.ts;
        ".omp/agent/APPEND_SYSTEM.md".text = ''
          ## Change Authorization

          Treat an explicit request to implement, modify, fix, or otherwise change something as authorization for the requested scope. Do not ask for confirmation on every implementation detail; make reasonable decisions and report them.

          A request to investigate, diagnose, explain, or review is not permission to change the user's files, configuration, persistent state, or external systems. Report findings and proposed changes first, then wait for explicit authorization.

          If it is unclear whether the user wants investigation or modification, assume investigation only and ask before making changes.

          After an authorized change, local and non-destructive verification is allowed. Do not perform consequential actions—such as deploying, applying configuration, restarting services, deleting data, or committing or pushing changes—without explicit authorization. Report the proposed action and wait for approval.
        '';
      }
    ];

    home.activation.ompSettings = hm.dag.entryAfter [ "linkGeneration" ] (
      {
        "config.yml" = cfg.settings;
        "models.yml" = cfg.models;
      }
      |> mapAttrsToList (
        file: settings:
        hm.generators.mkImpureConfigMerger {
          inherit pkgs;
          format = "yaml";
          empty = "{}";
          jqOperation = "$dynamic * $static";
          path = "${config.home.homeDirectory}/.omp/agent/${file}";
          staticSettings = yaml.generate "omp-${file}" settings;
        }
      )
      |> concatStringsSep "\n"
    );

    home.persistence."/persist".directories = [ ".omp" ];
  };
}
