{ container, lib, ... }:
with lib;
let
  # nspawn exposes this part of /persist early for user activation.
  userState = "/var/lib/nixos";
in
{
  options.environment.persistence = mkOption {
    type = types.attrsOf (
      types.submodule (
        { name, ... }: {
          options.directories = mkOption {
            apply =
              if name == "/persist" then
                filter (dir: dir.directory == userState || !(elem dir.directory container.mountPoints))
              else
                id;
          };
        }
      )
    );
  };

  config.environment.persistence."/persist" = {
    enable = mkDefault container.ephemeral;
    directories = [ userState ];
  };
}
