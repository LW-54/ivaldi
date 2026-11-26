{
  bound,
  lib,
  ...
}: let
  ingestTargets = lib.sort builtins.lessThan (
    lib.mapAttrsToList (_: s: "https://${s.host or s.subdomain}:${toString s.port}") bound."obs-ingest"
  );
in {
  nixos = {
    services.fluent-bit = {
      enable = true;
      settings = {
        service = {
          flush = 5;
          log_level = "info";
          "storage.path" = "/var/lib/fluent-bit/storage";
          "storage.sync" = "full";
          "storage.checksum" = "on";
          "storage.backlog.mem_limit" = "8M";
        };
        pipeline = {
          inputs = [
            {
              name = "systemd";
              tag = "host.journal";
              "storage.type" = "filesystem";
            }
          ];
          outputs = [
            {
              name = "null";
              match = "*";
            }
          ];
        };
      };
    };
    systemd.services.fluent-bit.serviceConfig = {
      StateDirectory = "fluent-bit";
      MemoryMax = "96M";
    };
    environment.etc."verft/fluent-node.json".text = builtins.toJSON {
      inherit ingestTargets;
      storageType = "filesystem";
      storageSync = "full";
      storageChecksum = true;
      nativeCgroupsPsi = true;
    };
  };
}
