{...}: {
  nixos = {
    services.harmonia.cache = {
      enable = true;
      settings.bind = "127.0.0.1:5000";
    };
    environment.etc."verft/harmonia-dev.json".text = builtins.toJSON {
      trustTier = "workstation-only";
      prodTrusted = false;
    };
  };
}
