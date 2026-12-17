{ config, lib, ... }:
with lib;
{
  config = mkIf config.host.enable {
    boot.kernelModules = [ "tcp_bbr" ];
    boot.kernelParams = [ "cfg80211.ieee80211_regdom=CN" ];
    boot.kernel.sysctl = {
      "net.ipv4.ip_forward" = 1;
      "net.core.default_qdisc" = "fq";
      "net.ipv4.tcp_congestion_control" = "bbr";
      "net.ipv4.tcp_mtu_probing" = 1;
    };
    networking = {
      useNetworkd = true;
      networkmanager.enable = true;
      proxy.noProxy = "127.0.0.1,localhost,internal.domain";
      firewall.enable = mkDefault true;
      nftables.enable = true;
    };

    services.mihomo.enable = mkDefault true;
  };
}
