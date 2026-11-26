{
  bound,
  lib,
  ...
}: let
  brokers = lib.sort builtins.lessThan (
    lib.mapAttrsToList (_: b: "${b.host or b.subdomain}:${toString b.port}") bound."nats-broker"
  );
in {
  nixos = {
    environment.etc."verft/nats-worker.json".text = builtins.toJSON {
      inherit brokers;
      role = "worker-only";
      lidCloseLockRequired = true;
      batteryHysteresis = {
        startPct = 35;
        stopPct = 25;
      };
      thermalWatchdogC = {
        pause = 80;
        abort = 90;
      };
    };
  };
}
