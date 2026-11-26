{
  bound,
  pkgs,
  lib,
  ...
}: {
  nixos = {
    environment.systemPackages = [pkgs.duckdb];
    environment.etc."verft/obs-parquet-archiver.json".text = builtins.toJSON {
      metricsApi = bound."obs:metrics-api".url;
      logsApi = bound."obs:logs-api".url;
      destinations = lib.sort builtins.lessThan (lib.attrNames bound."archive:parquet");
      memoryMaxMib = 512;
      zstdLevel = 9;
      preRedactionEnabled = true;
    };
  };
}
