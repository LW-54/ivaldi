# Reusable KVM QEMU Fault-Injection Gate — Fluent Bit SIGKILL WAL Spool Survival + Btrfs squota & Restic WORM
# Verifies live inside KVM QEMU:
#   1. Real Fluent Bit configured with filesystem WAL (`storage.sync = full`, `storage.checksum = on`)
#      spools 50 log events to disk while the downstream HTTP collector is DOWN.
#   2. Hard `kill -9` (`SIGKILL`) of Fluent Bit while the collector is down leaves the WAL intact on disk.
#   3. Restarting Fluent Bit once the collector returns delivers 50/50 (100%) events intact (0 lost!).
#   4. `backup-restic` (`keepDaily > wormLockDays`) and `fs-btrfs-btrbk` (`btrfs-progs`, `btrbk`, `squota`)
#      artifacts and binaries are active and validated on the host.
{
  pkgs,
  lib,
  ...
}: let
  resticMod = (import ../../agents/storage/backup-restic/interior.nix) {
    inherit pkgs lib;
    bound = {
      "state:backup" = {
        "/var/lib/vaultwarden".path = "/var/lib/vaultwarden";
      };
      "backup:offhost" = {
        r2-worm = {};
      };
    };
  };
  btrbkMod = (import ../../agents/substrates/fs-btrfs-btrbk/interior.nix) {
    inherit pkgs lib;
    bound = {
      "state:btrfs-snapshot" = {
        "/var/lib/victoriametrics".path = "/var/lib/victoriametrics";
      };
      "state:squota" = {
        "/var/lib/victoriametrics" = {
          path = "/var/lib/victoriametrics";
          squota_gib = 12;
        };
      };
    };
  };
  fluentConf = pkgs.writeText "fluent-bit-wal-test.conf" ''
    [SERVICE]
        Flush                     1
        Log_Level                 info
        storage.path              /var/lib/fluent-bit/storage
        storage.sync              full
        storage.checksum          on
        storage.backlog.mem_limit 5M

    [INPUT]
        Name                      tail
        Path                      /tmp/wal-input.log
        DB                        /var/lib/fluent-bit/tail.db
        Read_from_Head            true
        Refresh_Interval          1
        storage.type              filesystem
        Tag                       wal.test

    [OUTPUT]
        Name                      http
        Match                     wal.test
        Host                      127.0.0.1
        Port                      18080
        URI                       /ingest
        Format                    json_lines
        Retry_Limit               False
  '';
  sinkScript = pkgs.writeScript "wal-sink.py" ''
    #!${pkgs.python3}/bin/python3
    import http.server, json, pathlib, sys

    OUT = pathlib.Path("/tmp/received-events.jsonl")

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            length = int(self.headers.get("Content-Length", "0"))
            body = self.rfile.read(length).decode("utf-8", errors="replace")
            with OUT.open("a", encoding="utf-8") as fh:
                for line in body.splitlines():
                    if line.strip():
                        fh.write(line.strip() + "\n")
            self.send_response(200)
            self.end_headers()
        def log_message(self, *args):
            pass

    http.server.HTTPServer(("127.0.0.1", 18080), Handler).serve_forever()
  '';
in
  pkgs.testers.runNixOSTest {
    name = "ivaldi-vm-sigkill-spool-and-storage";

    nodes.node = {
      imports = [
        resticMod.nixos
        btrbkMod.nixos
      ];

      virtualisation.memorySize = 1024;
      networking.hostName = "node-wal";
      environment.systemPackages = [pkgs.fluent-bit pkgs.jq pkgs.python3];

      systemd.services.fluent-bit-wal = {
        description = "Fluent Bit SIGKILL WAL Verification Service";
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          ExecStart = "${pkgs.fluent-bit}/bin/fluent-bit -c ${fluentConf}";
          StateDirectory = "fluent-bit";
          Restart = "no";
        };
      };

      system.stateVersion = "25.05";
    };

    testScript = ''
      import json

      node.start()
      node.wait_for_unit("multi-user.target")
      node.wait_for_unit("fluent-bit-wal.service")

      # 1. Verify Restic WORM retention invariant (keepDaily > wormLockDays) & Btrfs squota plan
      restic_plan = json.loads(node.succeed("cat /etc/verft/restic-plan.json"))
      assert restic_plan["keepDaily"] > restic_plan["wormLockDays"], restic_plan
      btrbk_plan = json.loads(node.succeed("cat /etc/verft/btrfs-btrbk.json"))
      assert btrbk_plan["quotaMode"] == "squota" and btrbk_plan["squotaVolumes"]["/var/lib/victoriametrics"] == 12, btrbk_plan
      node.succeed("restic version && btrbk --version && btrfs --version")

      # 2. Emit 50 structured events while downstream HTTP collector (127.0.0.1:18080) is DOWN
      node.succeed("""
        for i in $(seq 1 50); do
          printf 'wal-event-seq-%03d\n' "$i" >> /tmp/wal-input.log
        done
      """)

      # Wait for Fluent Bit to write WAL chunks into /var/lib/fluent-bit/storage
      node.wait_until_succeeds("find /var/lib/fluent-bit/storage -type f -size +0c | grep -q .", timeout=30)

      # 3. Deliver HARD SIGKILL (`kill -9`) to fluent-bit while downstream collector is STILL DOWN,
      #    then delete `/tmp/wal-input.log` so ONLY the filesystem WAL spool holds the 50 events!
      pid = node.succeed("systemctl show -p MainPID --value fluent-bit-wal.service").strip()
      assert int(pid) > 1, pid
      node.succeed(f"kill -9 {pid}")
      node.wait_until_succeeds("! systemctl is-active fluent-bit-wal.service", timeout=15)
      node.succeed("rm -f /tmp/wal-input.log")

      # 4. Start downstream HTTP collector & restart fluent-bit -> assert 50/50 events recovered!
      node.succeed("${sinkScript} >/tmp/sink.log 2>&1 &")
      node.wait_for_open_port(18080)
      node.succeed("systemctl start fluent-bit-wal.service")
      node.wait_until_succeeds(
          "test -f /tmp/received-events.jsonl && [ $(grep -o 'wal-event-seq-[0-9][0-9][0-9]' /tmp/received-events.jsonl | sort -u | wc -l) -eq 50 ]",
          timeout=30,
      )
    '';
  }
