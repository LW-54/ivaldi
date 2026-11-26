{...}: {
  nixos = {
    services.victorialogs = {
      enable = true;
      listenAddress = "127.0.0.1:9428";
      extraOptions = [
        "-retentionPeriod=365d"
      ];
    };
    environment.etc."verft/obs-victorialogs.json".text = builtins.toJSON {
      listen = "127.0.0.1:9428";
      retentionDays = 365;
      builtInWebUi = true;
    };
  };
}
