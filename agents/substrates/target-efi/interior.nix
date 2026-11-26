{bound, ...}: {
  nixos = {
    boot.loader.systemd-boot = {
      enable = true;
      bootCounting = {
        enable = true;
        tries = 3;
      };
    };
    boot.loader.efi.canTouchEfiVariables = true;
    networking.hostName = bound."config:hostname".value;
    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "prohibit-password";
      };
    };
    system.stateVersion = "25.05";
  };
}
