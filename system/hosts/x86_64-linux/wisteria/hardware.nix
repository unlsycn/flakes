{ modulesPath, ... }:
{
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];

  services.qemuGuest.enable = true;

  boot = {
    # The virtual disk has no serial number or persistent by-id link.
    zfs.pools.system.devNodes = "/dev/disk/by-partuuid";
    loader.grub = {
      enable = true;
      configurationLimit = 5;
    };
    loader.timeout = 2;
    kernelParams = [
      "console=tty0"
      "console=ttyS0,115200n8"
      # Limit the ARC to 512 MiB on this 2 GiB guest.
      "zfs.zfs_arc_max=536870912"
    ];
  };

  disko.devices = {
    disk.main = {
      device = "/dev/disk/by-path/pci-0000:00:05.0";
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          bios = {
            size = "1M";
            type = "EF02";
            priority = 1;
          };
          boot = {
            size = "1G";
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = "/boot";
            };
          };
          zfs = {
            size = "100%";
            content = {
              type = "zfs";
              pool = "system";
            };
          };
        };
      };
    };

    zpool.system = {
      type = "zpool";
      options.ashift = "12";
      rootFsOptions = {
        mountpoint = "none";
        acltype = "posixacl";
        relatime = "on";
        compression = "zstd";
        xattr = "sa";
      };
      datasets = {
        root = {
          type = "zfs_fs";
          mountpoint = "/";
          options.mountpoint = "legacy";
        };
        nix = {
          type = "zfs_fs";
          mountpoint = "/nix";
          options.mountpoint = "legacy";
        };
      };
    };
  };
}
