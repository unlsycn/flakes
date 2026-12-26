{
  config,
  inputs,
  lib,
  pkgs,
  user,
  ...
}:
with lib;
let
  inherit (config.boot.loader.efi) efiSysMountPoint;
  inherit (config.boot.loader.systemd-boot) xbootldrMountPoint;
  entry = "hyperion-hyperv.conf";
  detectVirt = getExe' config.systemd.package "systemd-detect-virt";
  ensureDefault = pkgs.writeShellApplication {
    name = "hyperion-boot-default";
    runtimeInputs = [
      config.systemd.package
      pkgs.jq
    ];
    text = ''
      if [[ "$(systemd-detect-virt --vm)" != microsoft ]]; then
        exit 0
      fi
      entries=$(bootctl --esp-path=${efiSysMountPoint} --boot-path=${xbootldrMountPoint} --json=short list)
      if ! jq -e 'any(.[]; .id == "${entry}" and .isDefault)' <<< "$entries" >/dev/null; then
        bootctl set-default ${entry}
      fi
    '';
  };
in
{
  boot.loader.systemd-boot.extraInstallCommands = mkAfter ''
    ${pkgs.python3}/bin/python3 ${./install-hyperv-entry.py} \
      "$1" ${escapeShellArg efiSysMountPoint} ${escapeShellArg xbootldrMountPoint} ${entry}
    ${getExe ensureDefault}
  '';

  specialisation.hyperv.configuration = {
    system.nixos.tags = [ "hyperv" ];
    virtualisation.hypervGuest.enable = true;
    systemd.network.links."10-lan0".matchConfig = mkForce { Driver = "hv_netvsc"; };
    powerManagement.powertop.enable = mkForce false;
    systemd.sleep.settings.Sleep.AllowSuspend = false;
    home-manager.users.${user}.services.hypridle.suspendOnIdle = false;
    programs.hyprland.monitors.virtual = {
      output = "Virtual-1";
      # Hyper-V does not advertise 2560x1440.
      mode = "modeline 241.50 2560 2608 2640 2720 1440 1443 1448 1481 +hsync -vsync";
      scale = 1.25;
    };

    # The shared loader.conf must always default to the parent generation.
    system.build.installBootLoader = mkForce (
      pkgs.writeShellScript "install-hyperion-bootloader" ''
        set -eu
        profile=/nix/var/nix/profiles/system
        if [[ ! "$1" -ef "$profile/specialisation/hyperv" ]]; then
          echo "Hyper-V configuration does not belong to the selected system profile" >&2
          exit 1
        fi
        parent=$(${getExe pkgs.jq} -er '."org.nixos.bootspec.v1".toplevel' "$profile/boot.json")
        exec ${config.system.build.installBootLoader} "$parent"
      ''
    );
  };

  system.systemBuilderCommands = mkIf (!config.isSpecialisation) (mkAfter ''
    mv "$out/bin/switch-to-configuration" "$out/bin/switch-native"
    cat > "$out/bin/switch-to-configuration" <<EOF
    #!${pkgs.runtimeShell}
    if [[ "\$(${detectVirt} --vm)" == microsoft ]]; then
      exec "$out/specialisation/hyperv/bin/switch-to-configuration" "\$@"
    fi
    exec "$out/bin/switch-native" "\$@"
    EOF
    chmod +x "$out/bin/switch-to-configuration"
  '');

  # deploy-rs' stock NixOS activator removes the default from loader.conf.
  system.build.deployProfile =
    let
      inherit (inputs.deploy-rs.lib.${pkgs.stdenv.hostPlatform.system}.activate) custom;
      switch = action: ''
        cd /tmp
        exec "$PROFILE/bin/switch-to-configuration" ${action}
      '';
    in
    (
      custom
      // {
        dryActivate = switch "dry-activate";
        boot = switch "boot";
        test = switch "test";
      }
    )
      config.system.build.toplevel
      (switch "switch");
}
