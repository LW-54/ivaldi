# Reusable KVM QEMU Fault-Injection Gate — Closes Assumption A-008 (TUF Pull Rollback & Crash Recovery)
# Verifies live inside KVM QEMU:
#   1. Epoch 1 (CI-signed, healthy) commits via `verft-pull run` and writes Prometheus metrics.
#   2. Forged Epoch 2 (untrusted key) is rejected (`invNeverActivatesForged`).
#   3. Bad Epoch 2 (valid sig, failing `α` survival probe) triggers atomic rollback to Epoch 1
#      and persists `failed_epochs = [2]` on disk.
#   4. Across a FULL VM REBOOT, re-running `verft-pull` rejects Epoch 2 immediately (zero crash loop!).
#   5. Mid-switch power crash (`pending_epoch = 3`) is recovered on next tick (`crash_recovery_count = 1`),
#      and an emergency Offline Human Root-signed Epoch 4 commits cleanly!
{
  pkgs,
  lib,
  inputs,
}: let
  pullMod = (import ../../agents/gitops/pull/interior.nix) {
    inherit inputs pkgs lib;
    bound = {
      "cache:cdn" = {
        r2-cdn.url = "https://cache.example.invalid";
      };
      "critical-probes" = {
        sshd = {};
      };
    };
  };
in
  pkgs.testers.runNixOSTest {
    name = "ivaldi-vm-pull-rollback-a008";

    nodes.node = {
      imports = [pullMod.nixos];
      virtualisation.memorySize = 1024;
      networking.hostName = "node-pull";
      environment.systemPackages = [pkgs.jq pkgs.curl];
      system.stateVersion = "25.05";
    };

    testScript = ''
      import json

      node.start()
      node.wait_for_unit("multi-user.target")

      # Set up TUF keys (CI Snapshot key, Offline Human Root key, Forged attacker key) and mock switch tracker
      node.succeed("""
        mkdir -p /var/lib/verft-pull /tmp/mirror /tmp/keys /tmp/metrics
        verft-pull keygen --secret-out /tmp/keys/ci.sk --public-out /tmp/keys/ci.pk
        verft-pull keygen --secret-out /tmp/keys/root.sk --public-out /tmp/keys/root.pk
        verft-pull keygen --secret-out /tmp/keys/evil.sk --public-out /tmp/keys/evil.pk

        cat > /tmp/switch.sh <<'EOF'
      #!/bin/sh
      set -eu
      TOPLEVEL="$1"
      ACTION="$2"
      echo "$TOPLEVEL" > /var/lib/verft-pull/active-closure
      echo "$ACTION:$TOPLEVEL" >> /var/lib/verft-pull/switch.log
      EOF
        chmod +x /tmp/switch.sh

        cat > /tmp/probe.sh <<'EOF'
      #!/bin/sh
      set -eu
      CUR="$(cat /var/lib/verft-pull/active-closure)"
      case "$CUR" in
        *bad-gen2*) exit 1 ;;
        *) exit 0 ;;
      esac
      EOF
        chmod +x /tmp/probe.sh
      """)

      def publish(epoch, name, key_file):
          manifest = {
              "version": 1,
              "epoch": epoch,
              "git_rev": f"rev-{epoch}",
              "issued_at": 1000 + epoch * 10,
              "expires_at": 5000,
              "hosts": {
                  "node-pull": {
                      "system": "x86_64-linux",
                      "toplevel": f"/nix/store/0000000000000000000000000000000{epoch}-{name}",
                  }
              },
          }
          node.succeed(f"""
            cat > /tmp/mirror/calibration.json <<'EOF'
      {json.dumps(manifest)}
      EOF
            verft-pull sign --key-file {key_file} --manifest /tmp/mirror/calibration.json --out /tmp/mirror/calibration.json.sig
          """)

      run_cmd = (
          "verft-pull --json run --host node-pull --source /tmp/mirror "
          "--signing-key /tmp/keys/ci.pk --signing-key /tmp/keys/root.pk "
          "--state-file /var/lib/verft-pull/pull-state.json "
          "--lock-file /run/verft-switch.lock "
          "--metrics-out /tmp/metrics/pull.prom "
          "--now-secs 1100 "
          "--realise-cmd 'true' "
          "--profile-cmd 'true' "
          "--switch-cmd '/tmp/switch.sh {toplevel} {action}' "
          "--probe '/tmp/probe.sh'"
      )

      # 1. Epoch 1 (CI-signed, healthy) commits cleanly
      publish(1, "healthy-gen1", "/tmp/keys/ci.sk")
      out1 = json.loads(node.succeed(run_cmd))
      assert out1["action"] == "committed" and out1["epoch"] == 1, out1
      node.succeed("grep -q 'verft_pull_active_epoch{host=\"node-pull\"} 1' /tmp/metrics/pull.prom")

      # 2. Forged Epoch 2 (evil key) MUST be rejected without mutating active generation
      publish(2, "forged-gen2", "/tmp/keys/evil.sk")
      node.fail(run_cmd)
      node.succeed("grep -q 'healthy-gen1' /var/lib/verft-pull/active-closure")

      # 3. Bad Epoch 2 (CI-signed, fails alpha probe) MUST atomically roll back to Epoch 1 & quarantine Epoch 2
      publish(2, "bad-gen2", "/tmp/keys/ci.sk")
      node.fail(run_cmd)
      node.succeed("grep -q 'healthy-gen1' /var/lib/verft-pull/active-closure")
      st2 = json.loads(node.succeed("verft-pull --json status --state-file /var/lib/verft-pull/pull-state.json"))
      assert st2["active_epoch"] == 1 and 2 in st2["failed_epochs"] and st2["rollback_count"] == 1, st2

      # 4. Persist mirror & keys across FULL VM REBOOT, then confirm Epoch 2 is NEVER re-entered!
      node.succeed("cp -r /tmp/mirror /tmp/keys /tmp/switch.sh /tmp/probe.sh /var/lib/verft-pull/")
      node.shutdown()
      node.start()
      node.wait_for_unit("multi-user.target")

      run_cmd_persisted = (
          "verft-pull --json run --host node-pull --source /var/lib/verft-pull/mirror "
          "--signing-key /var/lib/verft-pull/keys/ci.pk --signing-key /var/lib/verft-pull/keys/root.pk "
          "--state-file /var/lib/verft-pull/pull-state.json "
          "--lock-file /run/verft-switch.lock "
          "--metrics-out /var/lib/verft-pull/pull.prom "
          "--now-secs 1200 "
          "--realise-cmd 'true' "
          "--profile-cmd 'true' "
          "--switch-cmd '/var/lib/verft-pull/switch.sh {toplevel} {action}' "
          "--probe '/var/lib/verft-pull/probe.sh'"
      )
      node.fail(run_cmd_persisted)
      st_post_reboot = json.loads(node.succeed("verft-pull --json status --state-file /var/lib/verft-pull/pull-state.json"))
      assert st_post_reboot["active_epoch"] == 1 and st_post_reboot["rollback_count"] == 1, st_post_reboot

      # 5. Simulate mid-switch crash during Epoch 3, then recover & commit Human-Root-signed Epoch 4!
      node.succeed("""
        jq '.pending_epoch = 3 | .max_seen_epoch = 3' /var/lib/verft-pull/pull-state.json > /var/lib/verft-pull/pull-state.json.new
        mv /var/lib/verft-pull/pull-state.json.new /var/lib/verft-pull/pull-state.json
      """)
      manifest4 = {
          "version": 1,
          "epoch": 4,
          "git_rev": "rev-4-human-root",
          "issued_at": 1150,
          "expires_at": 5000,
          "hosts": {
              "node-pull": {
                  "system": "x86_64-linux",
                  "toplevel": "/nix/store/00000000000000000000000000000004-healthy-gen4",
              }
          },
      }
      node.succeed(f"""
        cat > /var/lib/verft-pull/mirror/calibration.json <<'EOF'
      {json.dumps(manifest4)}
      EOF
        verft-pull sign --key-file /var/lib/verft-pull/keys/root.sk --manifest /var/lib/verft-pull/mirror/calibration.json --out /var/lib/verft-pull/mirror/calibration.json.sig
      """)
      out4 = json.loads(node.succeed(run_cmd_persisted))
      assert out4["action"] == "committed" and out4["epoch"] == 4 and out4["crashed_epoch_recovered"] == 3, out4
      st4 = json.loads(node.succeed("verft-pull --json status --state-file /var/lib/verft-pull/pull-state.json"))
      assert st4["active_epoch"] == 4 and 2 in st4["failed_epochs"] and 3 in st4["failed_epochs"] and st4["crash_recovery_count"] == 1, st4
    '';
  }
