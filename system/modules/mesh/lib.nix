{ lib }:
with lib;
rec {
  # Each host can reuse the local /16. Keep a container's /30 stable when
  # another container is added or removed.
  containerLink =
    ranges: name:
    let
      hash = builtins.hashString "sha256" "mesh-v1/container/${name}";
      prefix = removeSuffix ".0.0/16" ranges.containerPrefix;
      subnet = substring 0 2 hash |> fromHexString;
      base = substring 2 2 hash |> fromHexString |> builtins.bitAnd 252;
    in
    {
      hostAddress = "${prefix}.${toString subnet}.${toString (base + 1)}";
      localAddress = "${prefix}.${toString subnet}.${toString (base + 2)}";
    };

  networks = [
    "nebula"
    "tailnet"
    "public"
  ];

  serviceHosts =
    meshCfg: svc:
    {
      nebula = "${svc.serviceName}.${meshCfg.nebula.domain}";
      tailnet = "${svc.serviceName}.${meshCfg.tailnet.domain}";
    }
    // optionalAttrs (svc.public.domain != null) { public = svc.public.domain; };

  enabledNetworks = svc: networks |> filter (network: svc.exposure.${network});

  isExposed = svc: enabledNetworks svc != [ ];

  servesHttp = svc: svc.http.locations != { };

  hasRawPorts = svc: svc.tcp.ports != [ ] || svc.udp.ports != [ ];
}
