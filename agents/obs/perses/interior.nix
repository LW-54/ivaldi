{
  bound,
  lib,
  ...
}: {
  nixos = {
    services.perses = {
      enable = true;
      listenAddress = "127.0.0.1";
      port = 8080;
    };
    environment.etc."verft/obs-perses.json".text = builtins.toJSON {
      ui = "perses";
      metricsApi = bound."obs:metrics-api".url;
      tracesApi = bound."obs:traces-api".url;
      probes = lib.sort builtins.lessThan (lib.attrNames bound."panel-probes");
      stateVolumes = lib.sort builtins.lessThan (lib.attrNames bound."panel-state");
    };
  };
}
