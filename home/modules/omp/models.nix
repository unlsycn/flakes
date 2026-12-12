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
                requiresEffort = true;
              };
            }
            // optionalAttrs (model.api != null) { inherit (model) api; }
          );
      }
      // optionalAttrs (gateway.apiKeyFile != null) {
        apiKey = "!${getExe' pkgs.coreutils "cat"} ${gateway.apiKeyFile}";
      };

    programs.omp.settings =
      let
        qualify = model: "${provider}/${model}";
      in
      {
        modelRoles = mapAttrs (_: qualify) {
          default = "gemini-4-neon";
          slow = "gpt-6.2-astra";
          plan = "gemini-4-neon";
          smol = "deepseek-v4-pro:high";
          tiny = "deepseek-flash:high";
          commit = "deepseek-flash:high";
          task = "deepseek-v4-pro:high";
          vision = "gpt-6.2-sol";
          advisor = "gemini-4-carbon";
        };

        retry.fallbackChains = mapAttrs (_: map qualify) {
          default = [ "deepseek-v4-pro:max" ];
          task = [
            "gpt-6.2-sol:xhigh"
            "deepseek-v4-pro:max"
          ];
        };
      };
  };
}
