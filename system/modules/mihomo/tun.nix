{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.services.mihomo;
in
{
  imports = [ ./campus.nix ];

  config = mkIf (cfg.enable && cfg.tunMode) {
    services.mihomo.settings = {
      profile.store-fake-ip = true;
      sniffer = {
        enable = true;
        sniff = {
          HTTP = {
            ports = [
              80
              "8080-8880"
            ];
          };
          TLS = {
            ports = [
              443
              8443
            ];
          };
          QUIC = {
            ports = [
              443
              8443
            ];
          };
        };
      };
      tun = {
        stack = "system";
        dns-hijack = [
          "any:53"
          "tcp://any:53"
        ];
        auto-route = true;
        auto-detect-interface = true;
      };
      dns =
        let
          bootstrapIp = [
            "223.5.5.5"
            "119.29.29.29"
          ];
          cnDoh = [
            "https://doh.pub/dns-query"
            "https://dns.alidns.com/dns-query"
          ];
          fallbackDns = [
            "tls://8.8.4.4#DNS"
            "tls://1.0.0.1#DNS"
          ];
        in
        {
          listen = ":1053";
          ipv6 = true;
          enhanced-mode = "fake-ip";
          fake-ip-range = "28.0.0.1/8";
          fake-ip-filter = mkAfter [
            "+.lan"
            "+.local"
          ];

          nameserver = cnDoh;
          default-nameserver = bootstrapIp;
          proxy-server-nameserver = bootstrapIp ++ cnDoh;

          fallback = fallbackDns;
          fallback-filter = {
            geoip = true;
            geoip-code = "CN";
          };

          nameserver-policy = {
            "geosite:cn,private" = cnDoh;
            "geosite:gfw" = fallbackDns;
          };
        };
    };

    networking = {
      firewall = {
        trustedInterfaces = [ "Meta" ];
        checkReversePath = "loose";
      };
      networkmanager.dispatcherScripts = mkIf config.networking.networkmanager.enable [
        {
          source =
            let
              ssid = "Senesdanto";
              systemctl = getExe' pkgs.systemd "systemctl";
            in
            pkgs.writeShellScript "toggle-mihomo" ''
              INTERFACE=$1
              ACTION=$2
              if [ "$CONNECTION_ID" = "${ssid}" ]; then
                  case "$ACTION" in
                      up)
                          ${systemctl} stop mihomo.service
                          ;;
                      down)
                          ${systemctl} start mihomo.service
                          ;;
                  esac
              fi
            '';
        }
      ];
    };

    # networkd purges foreign policy rules on resume, killing TUN auto-route (lookup 2022)
    systemd.network = mkIf config.systemd.network.enable {
      config.networkConfig.ManageForeignRoutingPolicyRules = false;
    };

    systemd.services.mihomo.serviceConfig.ExecStopPost = mkIf config.services.resolved.enable [
      "-${getExe' pkgs.systemd "resolvectl"} flush-caches"
    ];
  };
}
