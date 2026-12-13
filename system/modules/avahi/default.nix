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
      settings.server.allow-interfaces = mkIf (config.mesh.surfaces.public.interfaces != [ ]) (
        mkDefault config.mesh.surfaces.public.interfaces
      );
    };

    mesh.surfaces.public.allowedUDPPorts = [ 5353 ];
  };
}
