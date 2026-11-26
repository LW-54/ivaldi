{...}: {
  nixos = {
    services.tailscale = {
      enable = true;
      openFirewall = true;
    };
    # ADR-0012 / A-006: never block headless boot or local SSH on mesh control plane reachability.
    systemd.network.wait-online.enable = false;
  };
}
