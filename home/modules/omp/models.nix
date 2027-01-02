{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  provider = "senesperejo";
in
{
  config = mkIf config.programs.omp.enable {
    programs.omp.models.providers.${provider} =
      let
        gateway = config.programs.llm-cli.gateway;
      in
      {
        baseUrl = "${gateway.url}/v1";
        api = "openai-completions";
        compat.thinkingFormat = "openai";
        models =
          pkgs.llmModels
          |> mapAttrsToList (
            _: model:
            {
              inherit (model) id name;
              reasoning = true;
              thinking = {
                mode = "effort";
                inherit (model) efforts defaultLevel;
                requiresEffort = !model.zeroAllowed;
              };
            }
            // optionalAttrs model.zeroAllowed { compat.reasoningDisableMode = "none-effort"; }
            // optionalAttrs (model.api != null) { inherit (model) api; }
          );
      }
      // optionalAttrs (gateway.apiKeyFile != null) {
        apiKey = "!${getExe' pkgs.coreutils "cat"} ${gateway.apiKeyFile}";
      };

    programs.omp.settings = {
      modelRoles = mapAttrs (_: model: "${provider}/${model}") {
        default = "gemini-4-neon";
        slow = "gpt-6.3-astra";
        plan = "gemini-4-neon";
        smol = "deepseek-v4-pro:high";
        tiny = "deepseek-flash:high";
        commit = "deepseek-flash:high";
        task = "deepseek-v4-pro:high";
        vision = "gpt-6.2-sol";
        advisor = "gemini-4-carbon";
      };

      retry = {
        enabled = true;
        maxRetries = 1000;
        # Honor provider delays and quota resets even when hours away.
        maxDelayMs = 0;
        modelFallback = false;
      };

      # Keep the selected model through context overflow and the first edit.
      contextPromotion.enabled = false;
      prewalk.enabled = false;
      prewalk.auto = "off";
      task.prewalk = false;
    };
  };
}
