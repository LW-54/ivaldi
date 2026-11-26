{...}: {
  nixos = {
    services.victoriatraces = {
      enable = true;
      listenAddress = "127.0.0.1:10428";
      retentionPeriod = "90d";
    };
    environment.etc."verft/obs-victoriatraces.json".text = builtins.toJSON {
      listen = "127.0.0.1:10428";
      retentionDays = 90;
    };
  };
}
