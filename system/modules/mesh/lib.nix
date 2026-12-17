{ lib }:
with lib;
rec {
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
