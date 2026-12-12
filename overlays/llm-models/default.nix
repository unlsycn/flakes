final: prev:
with prev.lib;
let
  families = {
    kimi = {
      efforts = [
        "low"
        "high"
        "max"
      ];
      defaultLevel = "max";
      models."kimi-k3.1-pro" = {
        name = "Kimi K3.1 Pro";
        inputModalities = [
          "text"
          "image"
          "video"
        ];
      };
    };

    glm = {
      efforts = [
        "low"
        "high"
        "max"
      ];
      defaultLevel = "max";
      inputModalities = [
        "text"
        "image"
      ];
      models = {
        "glm-5.4" = "GLM-5.4";
        "glm-5.3-flash" = "GLM-5.3 Flash";
      };
    };

    qwen = {
      efforts = [
        "low"
        "medium"
        "xhigh"
      ];
      defaultLevel = "xhigh";
      inputModalities = [
        "text"
        "image"
      ];
      models = {
        "qwen-3.8-flash" = "Qwen3.8 Flash";
        "qwen-3.8-max" = "Qwen3.8 Max";
      };
    };

    deepseek = {
      efforts = [
        "low"
        "high"
        "max"
      ];
      defaultLevel = "max";
      zeroAllowed = true;
      models = {
        deepseek-v4-pro = "DeepSeek V4 Pro";
        deepseek-flash = "DeepSeek Flash";
      };
    };

    claude = {
      efforts = [
        "low"
        "medium"
        "high"
        "xhigh"
        "max"
      ];
      defaultLevel = "high";
      models = {
        claude-opus-5-5 = "Claude Opus 5.5";
        claude-sonnet-5-5 = "Claude Sonnet 5.5";
        claude-haiku-5-5 = "Claude Haiku 5.5";
      };
    };

    gemini = {
      efforts = [
        "low"
        "medium"
        "high"
        "xhigh"
      ];
      defaultLevel = "xhigh";
      models = {
        "gemini-4-neon" = "Gemini 4 Neon";
        "gemini-4-hydrogen" = "Gemini 4 Hydrogen";
        "gemini-4-carbon" = {
          name = "Gemini 4 Carbon";
          efforts = [
            "low"
            "medium"
            "high"
          ];
          defaultLevel = "high";
        };
      };
    };

    gpt = {
      api = "openai-responses";
      efforts = [
        "low"
        "medium"
        "high"
        "xhigh"
        "max"
      ];
      defaultLevel = "xhigh";
      models = {
        "gpt-6-astra" = "GPT-6 Astra";
        "gpt-6.2-sol" = "GPT-6.2 Sol";
        "gpt-6.2-astra" = "GPT-6.2 Astra";
        "gpt-6.3-astra" = "GPT-6.3 Astra";
      };
    };

    grok = {
      efforts = [
        "low"
        "medium"
        "high"
        "xhigh"
      ];
      defaultLevel = "xhigh";
      models."grok-4.7" = "Grok 4.7";
    };
  };
in
{
  llmModels =
    families
    |> mapAttrsToList (
      _: family:
      family.models
      |> mapAttrs (
        id: spec:
        {
          api = null;
          zeroAllowed = false;
          inputModalities = null;
        }
        // removeAttrs family [ "models" ]
        // (if isString spec then { name = spec; } else spec)
        // {
          inherit id;
        }
      )
    )
    |> mergeAttrsList;
}
