{
  config,
  lib,
  self,
  meshLib,
  ...
}:
with lib;
let
  tool =
    pkgs: name: script: runtimeInputs:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = runtimeInputs ++ [
        pkgs.nix
        pkgs.sops
        pkgs.age
        (pkgs.python3.withPackages (ps: [
          ps.cryptography
          ps.pyyaml
        ]))
      ];
      text = ''
        export PYTHONPATH=${
          pkgs.linkFarm "credential-tools" {
            "offline.py" = ./offline.py;
            "identities.py" = ./identities.py;
            "internal_tls.py" = ../ca/certs.py;
            "cryonet.py" = ../cryonet/certs.py;
          }
        }
        exec python3 ${script} "$@"
      '';
    };
in
{
  _module.args.mkIdentityTool = tool;

  flake.mesh-credentials =
    let
      hosts = self.nixosConfigurations;
      directory =
        name: "system/hosts/${hosts.${name}.pkgs.stdenv.hostPlatform.system}/${name}/_generated";
    in
    {
      cryonet = {
        inherit (config.networks.internal) name prefixes;
        nodes =
          self.mesh-topology.nodes
          |> filterAttrs (_: n: n ? internal)
          |> mapAttrs (
            name: node: {
              inherit (node.internal) relay;
              dir = directory name;
              routes = [
                "${node.internal.addresses.v4}/32"
                node.internal.containerPrefix
              ];
              prefix = hosts.${name}.config.services.cryonet.settings.interface-prefix;
            }
          );
      };

      instances =
        meshLib.instances hosts
        |> map (
          {
            node,
            config,
            container,
          }:
          {
            inherit node container;
            needsIdentity = container != null && config.sops.secrets != { };
            dir = directory node;
            domains =
              config.security.serviceCertificates |> filterAttrs (_: c: c.issuer == "internal") |> attrNames;
            secrets =
              (
                (config.sops.secrets |> filterAttrs (name: _: !(hasPrefix "containers/" name)) |> attrValues)
                ++ (
                  config.home-manager.users or { } |> attrValues |> concatMap (home: attrValues home.sops.secrets)
                )
              )
              |> map (s: s.sopsFile |> toString |> removePrefix "${self.outPath}/")
              |> filter (hasPrefix "system/modules/")
              |> unique;
          }
        );
    };

  perSystem =
    { pkgs, inputs', ... }:
    let
      update = tool pkgs "update-credentials" ./credentials.py [
        pkgs.openssl
        inputs'.cryonet.packages.default
      ];
    in
    {
      apps.update-container-identities = {
        type = "app";
        program = getExe (tool pkgs "update-container-identities" ./identities.py [ ]);
        meta.description = "Prepare encrypted guest identities and review SOPS recipient changes";
      };
      apps.update-credentials = {
        type = "app";
        program = getExe update;
        meta.description = "Synchronize container identities, SOPS recipients and certificates";
      };
      pre-commit.settings.hooks.credentials = {
        enable = true;
        name = "credentials";
        entry = "${getExe update} --hook";
        pass_filenames = false;
        always_run = true;
      };
    };
}
