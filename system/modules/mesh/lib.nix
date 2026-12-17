{ lib }:
with lib;
let
  digest = kind: name: builtins.hashString "sha256" "mesh-v1/${kind}/${name}";
  subnet = prefix: part: "${removeSuffix "::/48" prefix}:${part}::/64";
  withSuffix = prefix: suffix: "${removeSuffix "::/64" prefix}:${suffix}";
in
rec {
  planes = [
    "internal"
    "tailnet"
    "public"
  ];

  internalPrefix = networks: id: subnet networks.internal.prefixes.v6 (toString id);
  tailnetPrefix =
    networks: name: subnet networks.tailnet.routedPrefix (digest "host" name |> substring 0 4);
  hostAddress = prefix: withSuffix prefix ":1";

  unreachableFallback = prefix: {
    Type = "unreachable";
    Destination = prefix;
    # Let lower-metric routes to the same prefix win. See https://docs.kernel.org/networking/vrf.html
    Metric = 4278198272;
  };

  containerId =
    name:
    let
      hash = digest "container" name;
    in
    genList (i: substring (i * 4) 4 hash) 4 |> concatStringsSep ":";

  containerAddresses =
    mesh: name:
    let
      addr = prefix: withSuffix prefix (containerId name);
    in
    optionalAttrs mesh.internal.enable { internal = addr mesh.internal.containerPrefix; }
    // optionalAttrs (mesh.tailnet.routedPrefix != null) { tailnet = addr mesh.tailnet.routedPrefix; };

  containerLink =
    networks: name:
    let
      hash = digest "container" name;
      prefix = removeSuffix ".0.0/16" networks.containerPrefix;
      part = substring 0 2 hash |> fromHexString;
      base = substring 2 2 hash |> fromHexString |> builtins.bitAnd 252;
    in
    {
      hostAddress = "${prefix}.${toString part}.${toString (base + 1)}";
      localAddress = "${prefix}.${toString part}.${toString (base + 2)}";
    };

  prefixes =
    networks: plane:
    attrValues networks.${plane}.prefixes
    ++ optional (plane == "tailnet") networks.tailnet.routedPrefix;

  isExposed = svc: any (p: svc.exposure.${p}) planes;
  servesHttp = svc: svc.http.locations != { };
  servicePorts = svc: {
    tcp = unique (
      svc.tcp.ports
      ++ optionals (servesHttp svc) [
        80
        443
      ]
    );
    udp = unique svc.udp.ports;
  };

  endpoints =
    networks: surfaces: svc:
    planes
    |> filter (p: svc.exposure.${p})
    |> flip genAttrs (
      plane:
      let
        host =
          if plane == "public" then svc.public.domain else "${svc.serviceName}.${networks.${plane}.domain}";
        ports =
          kind: optionalAttrs (svc.${kind}.ports != [ ]) { ${kind}.ports = unique svc.${kind}.ports; };
        binding = surfaces.${plane}.binding or null;
      in
      {
        inherit host;
      }
      // optionalAttrs (plane != "public") {
        target.addresses =
          if binding == null then
            throw "Missing ${plane} binding for ${svc.serviceName}"
          else
            attrValues binding.addresses;
      }
      // optionalAttrs (servesHttp svc) { url = "https://${host}"; }
      // ports "tcp"
      // ports "udp"
    );

  selectEndpoint =
    planes: service:
    planes |> map (plane: service.endpoints.${plane} or null) |> findFirst (ep: ep != null) null;

  resolveService =
    surfaces: service:
    [
      "internal"
      "tailnet"
    ]
    |> filter (plane: (surfaces.${plane}.binding or null) != null)
    |> (available: selectEndpoint available service);

  instances =
    hosts:
    hosts
    |> mapAttrsToList (
      node: host:
      [
        {
          inherit node;
          container = null;
          inherit (host) config;
        }
      ]
      ++ (
        host.config.containers
        |> filterAttrs (_: c: c.managed)
        |> mapAttrsToList (
          container: c: {
            inherit node container;
            inherit (c) config;
          }
        )
      )
    )
    |> concatLists;
}
