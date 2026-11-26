# Reusable KVM QEMU Fault-Injection Gate — Closes Assumption A-006 (Offline Boot & Mesh Decoupling)
# Verifies:
#   1. Headless boot reaches `multi-user.target` cleanly with ZERO internet & ZERO Tailscale control plane.
#   2. `sshd`, `tailscaled`, `vaultwarden`, `ntfy-sh`, and `caddy` all start cleanly offline.
#   3. Stopping `tailscaled` leaves `caddy-public` -> `vaultwarden`, `ntfy-sh`, and `sshd` 100% operational
#      (proving ADR-0012 / ADR-0017 Unification 6: zero `tailscaled` dependency on public ingress!).
{
  pkgs,
  lib,
  inputs,
}: let
  tailscaleMod = (import ../../agents/mesh/tailscale/interior.nix) {};
  caddyMod = (import ../../agents/mesh/caddy-public/interior.nix) {
    inherit lib;
    bound = {
      "config:domain".value = "example.invalid";
      "http:route" = {
        vault = {
          subdomain = "vault";
          port = 8222;
        };
        ntfy = {
          subdomain = "ntfy";
          port = 2586;
        };
      };
    };
  };
  vaultwardenMod = (import ../../agents/apps/vaultwarden/interior.nix) {
    inherit lib;
    self = {
      promises = [
        {
          polarity = "offer";
          ptype = "http:route";
          key = "vault";
          payload = {
            subdomain = "vault";
            port = 8222;
          };
        }
      ];
    };
    bound = {
      "config:domain".value = "example.invalid";
    };
  };
  ntfyMod = (import ../../agents/apps/notify-ntfy/interior.nix) {
    bound = {
      "config:domain".value = "example.invalid";
    };
  };
  gitMod = (import ../../agents/apps/git/interior.nix) {inherit pkgs lib;};
  pullMod = (import ../../agents/gitops/pull/interior.nix) {
    inherit inputs pkgs lib;
    bound = {
      "cache:cdn" = {
        r2-cdn.url = "https://cache.example.invalid";
      };
      "critical-probes" = {
        vaultwarden-alive = {};
        caddy-public = {};
        tailscale-alive = {};
      };
    };
  };
in
  pkgs.testers.runNixOSTest {
    name = "ivaldi-vm-offline-boot-a006";

    nodes.server = {
      imports = [
        tailscaleMod.nixos
        caddyMod.nixos
        vaultwardenMod.nixos
        ntfyMod.nixos
        gitMod.nixos
        pullMod.nixos
      ];

      virtualisation.memorySize = 1024;
      networking.hostName = "server-offline";
      environment.systemPackages = [pkgs.curl];
      services.openssh = {
        enable = true;
        settings.PasswordAuthentication = false;
      };
      # Use Caddy's offline internal CA (`local_certs`) so real TLS virtualHosts bind :443 offline without ACME
      services.caddy.globalConfig = ''
        local_certs
      '';
      system.stateVersion = "25.05";
    };

    testScript = ''
      server.start()
      server.wait_for_unit("multi-user.target")

      # 1. Verify headless boot did not block on WAN / Tailscale control plane
      server.wait_for_unit("sshd.service")
      server.wait_for_unit("tailscaled.service")
      server.wait_for_unit("vaultwarden.service")
      server.wait_for_unit("ntfy-sh.service")
      server.wait_for_unit("caddy.service")

      server.wait_for_open_port(22)
      server.wait_for_open_port(8222)
      server.wait_for_open_port(2586)
      server.wait_for_open_port(443)

      # 2. Verify local & Caddy-TLS-proxied health endpoints offline
      server.succeed("curl -fsS http://127.0.0.1:8222/alive")
      server.succeed("curl -fsS http://127.0.0.1:2586/v1/health")
      server.succeed("curl -kfsS --resolve vault.example.invalid:443:127.0.0.1 https://vault.example.invalid/alive")
      server.succeed("curl -kfsS --resolve ntfy.example.invalid:443:127.0.0.1 https://ntfy.example.invalid/v1/health")

      # 3. Verify W-Std wrapped git & rollback probe manifest exist
      server.succeed("git --version")
      server.succeed("test -s /etc/verft/pull-rollback-probes.json")

      # 4. Kill/stop tailscaled completely — public TLS ingress & core services MUST remain 100% healthy!
      server.succeed("systemctl stop tailscaled.service")
      server.succeed("curl -kfsS --resolve vault.example.invalid:443:127.0.0.1 https://vault.example.invalid/alive")
      server.succeed("curl -kfsS --resolve ntfy.example.invalid:443:127.0.0.1 https://ntfy.example.invalid/v1/health")
      server.succeed("systemctl is-active sshd.service caddy.service vaultwarden.service ntfy-sh.service")
    '';
  }
