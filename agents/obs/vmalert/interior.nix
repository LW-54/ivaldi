{
  bound,
  pkgs,
  lib,
  ...
}: let
  metricsUrl = bound."obs:metrics-api".url;
  rulesFile = pkgs.writeText "vmalert-rules.yml" ''
    groups:
      - name: verft-slo-heartbeat
        interval: 60s
        rules:
          - record: verft:up:ratio_1h
            expr: avg_over_time(up[1h])
  '';
in {
  nixos = {
    systemd.services.vmalert = {
      description = "VictoriaMetrics vmalert MWMBR SLO & Rollup Evaluator";
      after = ["network.target" "victoriametrics.service"];
      wantedBy = ["multi-user.target"];
      serviceConfig = {
        ExecStart = "${pkgs.victoriametrics}/bin/vmalert -rule=${rulesFile} -datasource.url=${metricsUrl} -remoteWrite.url=${metricsUrl} -httpListenAddr=127.0.0.1:8880";
        DynamicUser = true;
        Restart = "on-failure";
        MemoryMax = "128M";
        ProtectSystem = "strict";
        PrivateTmp = true;
      };
    };
    environment.etc."verft/obs-vmalert.json".text = builtins.toJSON {
      metricsApi = metricsUrl;
      logsApi = bound."obs:logs-api".url;
      notifySink = bound."notify:sink".url;
      sloProbes = lib.sort builtins.lessThan (lib.attrNames bound."slo-probes");
    };
  };
}
