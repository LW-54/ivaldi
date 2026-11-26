{...}: {
  nixos = {
    services.victoriametrics = {
      enable = true;
      listenAddress = "127.0.0.1:8428";
      retentionPeriod = "36";
      extraOptions = [
        "-memory.allowedPercent=40"
      ];
    };
    environment.etc."verft/obs-victoriametrics.json".text = builtins.toJSON {
      listen = "127.0.0.1:8428";
      retentionMonths = 36;
      maxDiskUsagePct = 80;
    };
  };
}
