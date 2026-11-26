{bound, ...}: {
  nixos = {
    boot.loader.grub.enable = false;
    boot.loader.generic-extlinux-compatible.enable = true;
    fileSystems."/" = {
      device = "/dev/disk/by-label/NIXOS_SD";
      fsType = "ext4";
    };
    networking.hostName = bound."config:hostname".value;
    services.openssh = {
      enable = true;
      settings.PasswordAuthentication = false;
    };
    system.stateVersion = "25.05";
  };
}
