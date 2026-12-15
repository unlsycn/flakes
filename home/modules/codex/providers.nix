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
  providers = {
    subscription = {
      model_provider = "openai";
      forced_login_method = "chatgpt";
      tui.status_line = [
        "five-hour-limit"
        "weekly-limit"
      ];
    };

    senesperejo = {
      model_provider = "senesperejo";
      model_providers.senesperejo = {
        name = "senesperejo";
        base_url = "${gateway.url}/v1";
        wire_api = "responses";
        auth = {
          command = getExe' pkgs.coreutils "cat";
          args = [ gateway.apiKeyFile ];
        };
      };
      tui.status_line = [
        "total-input-tokens"
        "total-output-tokens"
      ];
    };
  };
in
{
  options.programs.codex.provider = mkOption {
    type = providers |> attrNames |> types.enum;
    default = "subscription";
    description = "Use a ChatGPT subscription or the shared senesperejo gateway for new Codex threads.";
  };

  config = mkIf cfg.enable {
    programs.codex.settings = providers.${cfg.provider};

    assertions = [
      {
        assertion = cfg.provider == "senesperejo" -> gateway.apiKeyFile != null;
        message = "programs.codex.provider = \"senesperejo\" requires programs.llm-cli.gateway.apiKeyFile.";
      }
    ];
  };
}
