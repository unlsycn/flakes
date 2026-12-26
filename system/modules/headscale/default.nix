{
  config,
  lib,
  networks,
  pkgs,
  topology,
  ...
}:
with lib;
let
  tcfg = networks.tailnet;
  hsCfg = config.services.headscale;
  internal = config.mesh.internal;
  dataDir = "/var/lib/headscale";
  policyPath = "${dataDir}/policy.hujson";

  endpoints =
    topology.services
    |> filterAttrs (_: svc: svc.endpoints ? tailnet)
    |> mapAttrs (_: svc: svc.endpoints.tailnet);
in
{
  config = mkIf hsCfg.enable {
    services.headscale.settings = {
      server_url = "https://${tcfg.controlHost}";
      trusted_proxies = [ "127.0.0.1/32" ];
      inherit (tcfg) prefixes;
      # Headscale given names match the managed host names. Keep public DNS for bootstrap and fallback.
      control_dial_ips = mkIf internal.enable (
        topology.nodes
        |> filterAttrs (
          name: node: name != config.networking.hostName && node ? internal && (node.tailnet.client or false)
        )
        |> mapAttrs (_: _: internal.addresses.v4)
      );
      dns = {
        magic_dns = true;
        base_domain = tcfg.domain;
        override_local_dns = false;
        nameservers.split = { };
        extra_records =
          endpoints
          |> attrValues
          |> concatMap (
            ep:
            ep.target.addresses
            |> map (value: {
              name = ep.host;
              type = "AAAA";
              inherit value;
            })
          );
      };
      derp.server.enabled = false;
      policy = {
        mode = "file";
        path = policyPath;
      };
    };
    mesh.services.headscale = {
      exposure.public = true;
      public.domain = tcfg.controlHost;
      http.locations."/" = {
        proxyPass = "http://${hsCfg.address}:${toString hsCfg.port}";
        proxyWebsockets = true;
        # this location owns its complete proxy header set; letting the
        # recommended include add a second Host header makes Go reject with 400
        recommendedProxySettings = false;
        extraConfig = ''
          proxy_set_header Host $host;
          proxy_set_header True-Client-IP "";
          proxy_set_header X-Real-IP "";
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;

          proxy_buffering off;
        '';
      };
    };

    # The dial plan changes the connection address while retaining the public TLS name.
    services.nginx.virtualHosts.${tcfg.controlHost}.listenAddresses = mkIf internal.enable (mkAfter [
      internal.addresses.v4
    ]);
    mesh.surfaces.internal.firewall.allowedTCPPorts = mkIf internal.enable [ 443 ];

    environment.persistence."/persist".directories = [ dataDir ];

    systemd.services.headscale-policy-render =
      let
        policyRenderer = pkgs.writeShellApplication {
          name = "headscale-policy-render";
          runtimeInputs = [
            pkgs.coreutils
            hsCfg.package
          ];
          text =
            let
              staticPolicy = {
                groups = endpoints |> mapAttrs' (name: _: nameValuePair "group:svc-${name}" [ ]);
                tagOwners = genAttrs [
                  "tag:infra"
                  "tag:friends-accessible"
                  "tag:peer-relay"
                  "tag:subnet-router"
                ] (_: [ "group:admins" ]);
                grants = [
                  {
                    src = [ "autogroup:member" ];
                    dst = [ "autogroup:self" ];
                    ip = [ "*" ];
                  }
                  {
                    src = [ "group:admins" ];
                    dst = [ "tag:infra" ];
                    ip = config.services.openssh.ports |> map (port: "tcp:${toString port}");
                  }
                  {
                    src = [
                      "group:admins"
                      "group:friends"
                    ];
                    dst = [ "tag:peer-relay" ];
                    app."tailscale.com/cap/relay" = [ ];
                  }
                ]
                ++ (
                  endpoints
                  |> mapAttrsToList (
                    name: ep: {
                      src = [
                        "group:admins"
                        "group:svc-${name}"
                      ];
                      dst = ep.target.addresses |> map (address: "${address}/128");
                      ip =
                        [
                          "tcp"
                          "udp"
                        ]
                        |> concatMap (
                          protocol:
                          (
                            ep.${protocol}.ports or [ ]
                            ++ optionals (protocol == "tcp" && ep ? url) [
                              80
                              443
                            ]
                          )
                          |> unique
                          |> map (port: "${protocol}:${toString port}")
                        );
                    }
                  )
                );
              };

              initialPolicyFragments = {
                membership = {
                  groups = genAttrs [
                    "group:admins"
                    "group:friends"
                    "group:guests"
                  ] (_: [ ]);
                };
                sessions = {
                  groups = { };
                  grants = [ ];
                };
              };
            in
            ''
              policy_dir="$1"
              output="$2"
              state_dir=$(dirname "$output")

              install -d -m 0750 "$policy_dir"

              membership="$policy_dir/membership.hujson"
              sessions="$policy_dir/sessions.hujson"

              seed_fragment() (
                target="$1"
                content="$2"

                if [ -e "$target" ] || [ -L "$target" ]; then
                  exit 0
                fi

                tmp=$(mktemp "$policy_dir/.''${target##*/}.tmp.XXXXXX")
                trap 'rm -f "$tmp"' EXIT
                printf '%s\n' "$content" > "$tmp"
                chmod 0640 "$tmp"

                if ! ln -T "$tmp" "$target" 2>/dev/null; then
                  if [ -e "$target" ] || [ -L "$target" ]; then
                    exit 0
                  fi
                  echo "headscale-policy-render: failed to initialize $target" >&2
                  exit 1
                fi

                rm -f "$tmp"
                trap - EXIT
              )

              seed_fragment "$membership" ${escapeShellArg (builtins.toJSON initialPolicyFragments.membership)}
              seed_fragment "$sessions" ${escapeShellArg (builtins.toJSON initialPolicyFragments.sessions)}

              tmp=$(mktemp "$state_dir/policy.hujson.tmp.XXXXXX")
              trap 'rm -f "$tmp"' EXIT

              if ! ${
                pkgs.writers.writePython3 "headscale-policy-merge"
                  {
                    libraries = [ pkgs.python3Packages.hjson ];
                  }
                  ''
                    import hjson
                    import json
                    import sys


                    def merge(target, source, fragment_path, path=()):
                        for key, incoming in source.items():
                            current_path = (*path, key)

                            if key not in target:
                                target[key] = incoming
                                continue

                            existing = target[key]
                            if isinstance(existing, dict) and isinstance(incoming, dict):
                                merge(existing, incoming, fragment_path, current_path)
                            elif isinstance(existing, list) and isinstance(incoming, list):
                                existing.extend(incoming)
                            elif type(existing) is not type(incoming) or existing != incoming:
                                location = ".".join(current_path)
                                raise SystemExit(f"{fragment_path}: conflicting {location}")


                    def check_groups(value, path, known):
                        if isinstance(value, dict):
                            for key, item in value.items():
                                check_groups(key, path, known)
                                check_groups(item, path, known)
                        elif isinstance(value, list):
                            for item in value:
                                check_groups(item, path, known)
                        elif isinstance(value, str) and value.startswith("group:svc-"):
                            if value not in known:
                                raise SystemExit(f"{path}: unknown service group {value}")


                    policy = {}

                    for path in sys.argv[1:]:
                        with open(path, encoding="utf-8") as fh:
                            fragment = hjson.load(fh)

                        if not isinstance(fragment, dict):
                            raise SystemExit(
                                f"{path}: top-level policy fragment must be an object"
                            )

                        if path != sys.argv[1]:
                            check_groups(fragment, path, policy["groups"])
                        merge(policy, fragment, path)

                    for name, members in policy["groups"].items():
                        policy["groups"][name] = list(dict.fromkeys(members))

                    print(json.dumps(policy, indent=2, sort_keys=True))
                  ''
              } ${pkgs.writeText "headscale-static-policy.json" (builtins.toJSON staticPolicy)} "$membership" "$sessions" > "$tmp"; then
                echo "headscale-policy-render: failed to merge policy fragments" >&2
                exit 1
              fi

              policy_check_args=()
              if ! ${systemctl} -q is-active headscale.service; then
                policy_check_args+=(--bypass-grpc-and-access-database-directly)
              fi

              if ! headscale \
                --config ${hsCfg.configFile} \
                --force policy check \
                "''${policy_check_args[@]}" \
                -f "$tmp"
              then
                echo "headscale-policy-render: rendered policy is invalid" >&2
                exit 1
              fi

              chmod 0440 "$tmp"
              mv -T "$tmp" "$output"
              trap - EXIT
            '';
        };
        systemctl = getExe' pkgs.systemd "systemctl";
        reloadHeadscale = pkgs.writeShellScript "headscale-policy-reload" ''
          if ${systemctl} -q is-active headscale.service; then
            exec ${systemctl} --no-block reload headscale.service
          fi
        '';
      in
      {
        description = "Render Headscale file policy from static and runtime fragments";
        before = [ "headscale.service" ];
        wantedBy = [ "headscale.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          User = hsCfg.user;
          Group = hsCfg.group;
          StateDirectory = "headscale";
          StateDirectoryMode = "0750";
          ExecStartPost = "+${reloadHeadscale}";
        };
        script = ''
          ${getExe policyRenderer} ${dataDir}/policy.d ${policyPath}
        '';
      };

    systemd.services.headscale = {
      requires = [ "headscale-policy-render.service" ];
      after = [ "headscale-policy-render.service" ];
      serviceConfig.ExecReload = "${getExe' pkgs.coreutils "kill"} -HUP $MAINPID";
    };
  };
}
