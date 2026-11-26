{bound, ...}: {
  nixos = {
    boot.isContainer = true;
    networking.hostName = bound."config:hostname".value;
    system.stateVersion = "25.05";
  };
}
