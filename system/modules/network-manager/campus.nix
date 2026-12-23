{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  nm = config.networking.networkmanager;
  inherit (config.services) mihomo resolved;

  campusDomain = "shanghaitech.edu.cn";
  campusDns = {
    ipv4 = [
      "10.15.44.11"
      "10.13.6.2"
      "10.200.200.200"
    ];
    ipv6 = [
      "2001:da8:801d:f2c:10:100:f:2c0b"
      "2001:250:6041:1301::200"
    ];
  };
  campusRoutes = [
    "100.64.0.0/10" # RFC 6598 addresses returned by campus DNS
    "10.15.44.75/32" # egate-new
  ];
  unspecifiedIPv4 = "0.0.0.0";
in
{
  config = mkIf (nm.enable && resolved.enable && mihomo.enable && mihomo.tunMode) {
    networking.networkmanager.dispatcherScripts = [
      {
        source =
          let
            dnsPattern = addresses: addresses |> concatMapStringsSep "|" (address: ''*" ${address} "*'');
            routes = campusRoutes |> concatMapStringsSep ", " (prefix: "${prefix} $IP4_GATEWAY");
          in
          pkgs.writeShellScript "campus-network" ''
            [ "$2" = up ] || exit 0

            # ShanghaiTech and eduroam advertise different DNS servers. Other campuses share the eduroam SSID.
            case " $IP4_NAMESERVERS $IP6_NAMESERVERS " in
              ${dnsPattern campusDns.ipv4}) family=ipv4 ;;
              ${dnsPattern campusDns.ipv6}) family=ipv6 ;;
              *) exit 0 ;;
            esac

            # Keep the DNS route and the paths to campus services local to this activation.
            settings=("+$family.dns-search" "~${campusDomain}")
            if [[ -n "$IP4_GATEWAY" && "$IP4_GATEWAY" != ${unspecifiedIPv4} ]]; then
              settings+=(+ipv4.routes "${routes}")
            fi
            ${getExe' nm.package "nmcli"} device modify "$1" "''${settings[@]}"
          '';
      }
    ];
  };
}
