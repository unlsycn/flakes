{
  config,
  inputs,
  lib,
  networks,
  pkgs,
  topology,
  ...
}:
with lib;
let
  cfg = config.mesh.internal;
in
{
  config = mkIf cfg.babel.enable {
    services.cryonet-costd = {
      enable = mkDefault true;
      # Let costd penalize packet loss while Babel checks neighbor reachability.
      settings.babel-limit = mkDefault 1;
    };

    services.bird = {
      enable = true;
      config =
        let
          cn = config.services.cryonet;
          costs = config.services.cryonet-costd;
          prefix = cn.settings.interface-prefix;
          hello = costs.settings.babel-hello-ms;
          route = family: node: if family == "ipv4" then "${node.addresses.v4}/32" else node.containerPrefix;

          # Only cryoc knows the shortened interface names used for long hostnames.
          admissions =
            family:
            let
              peers =
                topology.nodes |> filterAttrs (name: node: node ? internal && name != config.networking.hostName);
            in
            pkgs.runCommand "babel-${family}-peers" { } (
              ''
                touch "$out"
              ''
              + (
                peers
                |> mapAttrsToList (
                  name: node:
                  let
                    cert = ../../.. + "/${inputs.self.mesh-credentials.cryonet.nodes.${name}.dir}/cryonet.crt";
                    networks =
                      if node.internal.relay then
                        peers |> attrValues |> map (p: route family p.internal)
                      else
                        [ (route family node.internal) ];
                  in
                  ''
                    iface=$(${getExe' cn.package "cryoc"} cert inspect ${cert} --interface-prefix ${prefix} --json | ${getExe pkgs.jq} -er '.interface_name')
                    printf 'if ifname = "%s" && net ~ [ ${concatStringsSep ", " networks} ] then accept;\n' "$iface" >>"$out"
                  ''
                )
                |> concatStringsSep "\n"
              )
            );

          channel = family: ''
            ${family} {
              import filter {
                include "${admissions family}";
                reject;
              };
              export filter {
                if net = ${route family cfg} then accept;
                ${optionalString cfg.relay.enable "if source = RTS_BABEL then accept;"}
                reject;
              };
            };
          '';
          kernel = family: source: ''
            protocol kernel kernel${family} {
              ipv${family} {
                import none;
                export filter {
                  if source != RTS_BABEL then reject;
                  krt_prefsrc = ${source};
                  accept;
                };
              };
            }
          '';
        in
        ''
          router id ${cfg.addresses.v4};
          protocol device {}
          protocol direct mesh_local { ipv4; interface "${networks.internal.name}"; }
          protocol static mesh_subnet { ipv6; route ${cfg.containerPrefix} unreachable; }
          ${kernel "4" cfg.addresses.v4}
          ${kernel "6" cfg.addresses.v6}
          protocol babel mesh_babel {
            randomize router id yes;
            ${optionalString costs.enable ''include "${costs.configFile}";''}
            interface "${prefix}*" {
              type wired;
              hello interval ${toString hello} ms;
              update interval ${toString (4 * hello)} ms;
              limit ${toString costs.settings.babel-limit};
              extended next hop on;
              rxcost 500;
            };
            ${channel "ipv4"}
            ${channel "ipv6"}
          }
        '';
    };
  };
}
