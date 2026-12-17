{
  config,
  lib,
  ...
}:
with lib;
{
  config = mkIf config.services.avahi.enable {
    services.avahi = {
      openFirewall = false;
      settings.server.allow-interfaces = mkIf (
        (config.mesh.surfaces.physical.binding.interfaces or [ ]) != [ ]
      ) (mkDefault (config.mesh.surfaces.physical.binding.interfaces or [ ]));
    };

    mesh.surfaces.physical.firewall.allowedUDPPorts = [ 5353 ];
  };
}
