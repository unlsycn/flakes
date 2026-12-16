{ config, lib, ... }:
with lib;
{
  config = mkIf config.services.cliproxyapi.enable {
    services.cliproxyapi = {
      # DeepSeek V4 Pro is routed to Flash until Pro comes back; clients keep
      # asking for `deepseek-v4-pro` and only this mapping changes.
      models."deepseek-v4-pro" = {
        upstream = "deepseek-flash";
        input-modalities = [ "text" ];
      };

      oauth.antigravity = {
        models = {
          "gemini-4-neon" = "gemini-4-neon-xhigh";
          "claude-opus-5-5" = "claude-opus-5-5-high";
          "claude-sonnet-5-5" = "claude-sonnet-5-5-high";
        };
        settings = {
          antigravity-credits = false;
          tos-pause-window = "6h";
          connection-pool = {
            enabled = true;
            idle-conn-timeout = "30s";
            max-idle-conns-per-host = 2;
          };
        };
      };

      providers = {
        aistudio = {
          baseUrl = "https://generativelanguage.googleapis.com";
          gemini.models = [
            "gemini-4-neon"
            "gemini-4-carbon"
            "gemini-4-hydrogen"
          ];
        };

        bigman = {
          priority = 60;
          codex.models = [
            "gpt-6-astra"
            "gpt-6.2-sol"
            "gpt-6.2-astra"
            "gpt-6.3-astra"
            "deepseek-flash"
          ];
        };

        shaobing = {
          enable = false;
          codex.models = [
            "gpt-6-astra"
            "grok-4.7"
            "deepseek-flash"
            "deepseek-v4-pro"
          ];
        };

        cat = {
          secretHeaders = {
            CF-Access-Client-Id = "cf-access-client-id";
            CF-Access-Client-Secret = "cf-access-client-secret";
          };
          openai.models = {
            "kimi-k3.1-pro" = "kimi-code-cn/k3.1-pro";
            "glm-5.4" = "zcode/GLM-5.4";
            "glm-5.3-flash" = "zcode/GLM-5.3-Flash";
            "qwen-3.8-flash" = "qoder-cn/efficient";
            "qwen-3.8-max" = "qoder-cn/performance";
          };
        };

        eba = {
          priority = 10;
          openai.models = [
            "gpt-6-astra"
            "gpt-6.2-sol"
            "gpt-6.2-astra"
            "grok-4.7"
          ];
          claude.models = [
            "claude-opus-5-5"
            "claude-sonnet-5-5"
            "claude-haiku-5-5"
          ];
        };

        deepseek = {
          baseUrl = "https://api.deepseek.com";
          openai.models = [
            "deepseek-flash"
            "deepseek-v4-pro"
          ];
        };

        sese = {
          enable = false;
          openai.models = [
            "gpt-6-astra"
            "gpt-6.2-sol"
            "gpt-6.2-astra"
            "deepseek-flash"
            "deepseek-v4-pro"
            "claude-opus-5-5"
            "claude-sonnet-5-5"
            "claude-haiku-5-5"
          ];
        };
      };
    };
  };
}
