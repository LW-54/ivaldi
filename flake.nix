{
  description = "Ivaldi — Optional Reusable Promise-Theory Agent Library, Schemas, Stateless Policy Emitters & KVM Fault-Injection Gates";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    crane.url = "github:ipetkov/crane";
    baugr = {
      url = "github:LW-54/baugr";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.crane.follows = "crane";
    };
    verft = {
      url = "github:LW-54/verft";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.crane.follows = "crane";
      inputs.baugr.follows = "baugr";
    };
    impermanence = {
      url = "github:nix-community/impermanence";
      flake = false;
    };
    hjem = {
      url = "github:feel-co/hjem";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    nixpkgs,
    baugr,
    verft,
    ...
  } @ inputs: let
    inherit (nixpkgs) lib;
    systems = ["x86_64-linux" "aarch64-linux"];
    forAllSystems = f:
      lib.genAttrs systems (system:
        f {
          inherit system;
          pkgs = import nixpkgs {inherit system;};
        });

    # Strict `lib.fileset.toSource` exports (ZERO `${self}` references!) so downstream L3 fleets
    # (`skidbladnir`) compose `ivaldi` cleanly without hashing docs, tests, or CI workflows.
    rootDir = lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.unions [
        ./schemas
        ./policies
        ./profiles
        ./agents
      ];
    };
    agentsDir = lib.fileset.toSource {
      root = ./agents;
      fileset = ./agents;
    };
    profilesDir = lib.fileset.toSource {
      root = ./profiles;
      fileset = ./profiles;
    };
    schemasDir = lib.fileset.toSource {
      root = ./schemas;
      fileset = ./schemas;
    };
    policiesDir = lib.fileset.toSource {
      root = ./policies;
      fileset = ./policies;
    };

    syntheticRootDir = lib.fileset.toSource {
      root = ./tests/synthetic-fleet;
      fileset = ./tests/synthetic-fleet;
    };

    emittersSrc = lib.fileset.toSource {
      root = ./emitters;
      fileset = ./emitters;
    };

    nixFilesSrc = lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.unions [
        ./flake.nix
        ./agents
        ./tests
      ];
    };

    # Realize Ivaldi's standalone W-Std packages & composable devShells via Verft (zero fleet needed)
    ivaldiSelf = verft.lib.realize {
      inherit inputs;
      roots = [rootDir];
    };

    # Realize the synthetic fleet (Ivaldi + synthetic hosts/sessions/policies) for F2 verification
    syntheticRealized = verft.lib.realize {
      inherit inputs;
      roots = [rootDir syntheticRootDir];
      fleetRoot = "fleet";
    };

    mkEmitter = pkgs: name: relPath:
      pkgs.writeShellApplication {
        name = "ivaldi-emit-${name}";
        runtimeInputs = [pkgs.python3];
        text = ''
          exec python3 ${emittersSrc}/${relPath} "$@"
        '';
      };

    mkSyntheticFleetCheck = system: pkgs: let
      baugrBin = "${baugr.packages.${system}.baugr}/bin/baugr";
      baugrDocBin = "${baugr.packages.${system}.baugr-doc}/bin/baugr-doc";
      commonArgs = "--strict-schemas --root ${rootDir} --root ${syntheticRootDir}";
    in
      pkgs.runCommand "ivaldi-synthetic-fleet-check" {nativeBuildInputs = [pkgs.jq];} ''
        set -euo pipefail

        echo "=== 1. Strict ERG-L2 + Promise + SST + Invariant + Cedar Verification ==="
        ${baugrBin} ${commonArgs} check

        echo "=== 2. SST γ(3,4) Reverse Impact Cone & baugr-doc Projection ==="
        ${baugrBin} ${commonArgs} graph --impact obs-victoriametrics
        ${baugrBin} ${commonArgs} --json graph | ${baugrDocBin} --out "$TMPDIR/docs"
        test -s "$TMPDIR/docs/index.md"
        test -s "$TMPDIR/docs/promises.md"
        grep -q "http:route" "$TMPDIR/docs/promises.md"

        echo "=== 3. All 6 Cedar L3+ Policy Plane Projections ==="
        for action in read-secret assume-capability admit-agent mesh-connect nats-queue obs-query; do
          echo "--- plane: $action ---"
          ${baugrBin} ${commonArgs} --json project "$action" | jq -e 'type == "object"' >/dev/null
        done

        echo "=== 4. Positive & Negative Adversarial Cedar Proofs ==="
        # Positive: AI observer MAY assume obs-mcp-ro capability and query victoria-ro
        ${baugrBin} ${commonArgs} explain session-ai-obs assume-capability obs-mcp-ro
        ${baugrBin} ${commonArgs} explain session-ai-obs obs-query victoria-ro

        # Negative: AI observer MUST NOT read ANY secret (forbid-ai-all-secrets)
        if ${baugrBin} ${commonArgs} explain session-ai-obs read-secret vaultwarden-master; then
          echo "ERROR: session-ai-obs was unexpectedly allowed to read vaultwarden-master!" >&2
          exit 1
        fi

        # Negative: Prod server MUST NOT admit workstation cache agent (forbid-workstation-cache-on-prod)
        if ${baugrBin} ${commonArgs} explain server-a admit-agent harmonia-dev; then
          echo "ERROR: server-a was unexpectedly allowed to admit harmonia-dev!" >&2
          exit 1
        fi

        # Negative: Online human session MUST NOT assume offline break-glass capability
        if ${baugrBin} ${commonArgs} explain session-admin assume-capability breakglass-root; then
          echo "ERROR: online session-admin was unexpectedly allowed to assume breakglass-root!" >&2
          exit 1
        fi

        # Negative: Offline break-glass session MUST NOT assume online admin capability
        if ${baugrBin} ${commonArgs} explain session-breakglass assume-capability github-cli; then
          echo "ERROR: offline session-breakglass was unexpectedly allowed to assume github-cli!" >&2
          exit 1
        fi

        echo "IVALDI_SYNTHETIC_FLEET_CHECK_OK" > $out
      '';

    mkS1EquivCheck = system: pkgs: let
      baugrBin = "${baugr.packages.${system}.baugr}/bin/baugr";
      commonArgs = "--strict-schemas --root ${rootDir} --root ${syntheticRootDir}";
      r = syntheticRealized;

      desugaredFiles =
        lib.genAttrs r.allAgentIds
        (aid: pkgs.writeText "ivaldi-nix-desugar-${aid}.json" (builtins.toJSON r.desugaredAgents.${aid}));
      resolvedFiles =
        lib.genAttrs r.allSuperagentIds
        (sid: pkgs.writeText "ivaldi-nix-resolve-${sid}.json" (builtins.toJSON r.resolvedBindings.${sid}));

      # Realize all 4 synthetic NixOS hosts (verifying zero interior piercing & real NixOS modules!)
      serverCfg = r.nixosConfigurations.server-a.config;
      laptopCfg = r.nixosConfigurations.laptop-a.config;
      edgeCfg = r.nixosConfigurations.edge-arm.config;
      isoCfg = r.nixosConfigurations.live-iso.config;

      hostAssertions = assert serverCfg.networking.hostName == "server-a";
      assert serverCfg.boot.loader.systemd-boot.enable == true;
      assert serverCfg.boot.loader.systemd-boot.bootCounting.enable == true;
      assert serverCfg.boot.loader.systemd-boot.bootCounting.tries == 3;
      assert serverCfg.systemd.network.wait-online.enable == false;
      assert serverCfg.services.tailscale.enable == true;
      assert serverCfg.services.caddy.enable == true;
      assert serverCfg.services.vaultwarden.enable == true;
      assert serverCfg.services.ntfy-sh.enable == true;
      assert serverCfg.services.lldap.enable == true;
      assert serverCfg.services.victoriametrics.enable == true;
      assert serverCfg.services.victorialogs.enable == true;
      assert serverCfg.services.victoriatraces.enable == true;
      assert serverCfg.services.perses.enable == true;
      assert serverCfg.services.fluent-bit.enable == true;
      assert serverCfg.services.nats.enable == true;
      assert serverCfg.services.postgresql.enable == true;
      assert laptopCfg.networking.hostName == "laptop-a";
      assert laptopCfg.services.harmonia.cache.enable == true;
      assert laptopCfg.security.tpm2.enable == true;
      assert edgeCfg.networking.hostName == "edge-arm";
      assert r.nixosConfigurations.edge-arm.pkgs.stdenv.hostPlatform.system == "aarch64-linux";
      assert isoCfg.networking.hostName == "live-iso";
      assert builtins.isString serverCfg.system.build.toplevel.drvPath;
      assert builtins.isString laptopCfg.system.build.toplevel.drvPath;
      assert builtins.isString edgeCfg.system.build.toplevel.drvPath;
      assert builtins.isString isoCfg.system.build.toplevel.drvPath;
      assert builtins.isString shells.default.drvPath;
      assert builtins.isString shells.docs.drvPath;
      assert builtins.isString shells.formal.drvPath; true;

      gitPkg = (ivaldiSelf.standalonePackages system).git;
      shells = ivaldiSelf.devShells system;
    in
      assert hostAssertions;
        pkgs.runCommand "ivaldi-s1-erg-l2-equiv" {nativeBuildInputs = [pkgs.jq];} ''
          set -euo pipefail

          echo "=== S1 Bit-for-Bit Desugar Equivalence (${toString (builtins.length r.allAgentIds)} agents) ==="
          ${lib.concatMapStringsSep "\n" (aid: ''
              ${baugrBin} ${commonArgs} desugar --agent ${aid} | jq -S . > rust-desugar-${aid}.json
              jq -S . ${desugaredFiles.${aid}} > nix-desugar-${aid}.json
              diff -u rust-desugar-${aid}.json nix-desugar-${aid}.json
            '')
            r.allAgentIds}

          echo "=== S1 Bit-for-Bit Resolve Equivalence (${toString (builtins.length r.allSuperagentIds)} closed superagents) ==="
          ${lib.concatMapStringsSep "\n" (sid: ''
              ${baugrBin} ${commonArgs} resolve ${sid} | jq -S . > rust-resolve-${sid}.json
              jq -S . ${resolvedFiles.${sid}} > nix-resolve-${sid}.json
              diff -u rust-resolve-${sid}.json nix-resolve-${sid}.json
            '')
            r.allSuperagentIds}

          echo "=== W-Std Standalone Package Smoke ==="
          ${gitPkg}/bin/git --version

          echo "IVALDI_S1_ERG_L2_AND_NIXOS_REALIZATION_OK" > $out
        '';

    mkEmittersTest = system: pkgs: let
      baugrBin = "${baugr.packages.${system}.baugr}/bin/baugr";
      commonArgs = "--strict-schemas --root ${rootDir} --root ${syntheticRootDir}";
      emitSops = mkEmitter pkgs "sops" "sops/main.py";
      emitTailscale = mkEmitter pkgs "tailscale" "tailscale/main.py";
      emitNats = mkEmitter pkgs "nats" "nats/main.py";
    in
      pkgs.runCommand "ivaldi-emitters-test" {nativeBuildInputs = [pkgs.jq];} ''
        set -euo pipefail

        cat > keys.json <<'EOF'
        {
          "breakglass": ["age1breakglass000000000000000000000000000000000000000000000"],
          "server-a": "age1servera00000000000000000000000000000000000000000000000",
          "laptop-a": "age1laptopa00000000000000000000000000000000000000000000000",
          "edge-arm": "age1edgearm00000000000000000000000000000000000000000000000"
        }
        EOF

        echo "=== 1. emit-sops & --audit drift detection ==="
        ${baugrBin} ${commonArgs} --json project read-secret > read-secret.json
        ${emitSops}/bin/ivaldi-emit-sops --keys keys.json < read-secret.json > generated.sops.yaml
        grep -q "vaultwarden-master" generated.sops.yaml
        grep -q "recovery\\\\.sops\\\\.yaml" generated.sops.yaml
        grep -q "age1breakglass00000" generated.sops.yaml
        ${emitSops}/bin/ivaldi-emit-sops --keys keys.json --audit generated.sops.yaml < read-secret.json

        cp generated.sops.yaml drifted.sops.yaml
        echo "# manual drift" >> drifted.sops.yaml
        if ${emitSops}/bin/ivaldi-emit-sops --keys keys.json --audit drifted.sops.yaml < read-secret.json; then
          echo "ERROR: emit-sops --audit failed to catch drift!" >&2
          exit 1
        fi

        echo "=== 2. emit-tailscale least-privilege policy ==="
        ${baugrBin} ${commonArgs} --json project mesh-connect \
          | ${emitTailscale}/bin/ivaldi-emit-tailscale > tailscale.json
        jq -e '.tagOwners["tag:server-a"] != null and .tagOwners["tag:obs"] != null' tailscale.json >/dev/null
        jq -e '[.acls[] | select((.src | any(startswith("tag:"))) and (.dst | index("*:*") != null))] | length == 0' tailscale.json >/dev/null

        echo "=== 3. emit-nats JetStream RBAC least-privilege ==="
        ${baugrBin} ${commonArgs} --json project nats-queue \
          | ${emitNats}/bin/ivaldi-emit-nats > nats.json
        jq -e '.jetstream == true and .authorization.default_permissions.publish.deny == [">"]' nats.json >/dev/null
        jq -e '.authorization.users[] | select(.user == "server-a") | (.permissions.publish.allow | index("jobs.>") != null)' nats.json >/dev/null
        jq -e '.authorization.users[] | select(.user == "laptop-a") | ((.permissions.subscribe.allow | index("jobs.work.>") != null) and (.permissions.publish.allow | index("jobs.submit.>") == null))' nats.json >/dev/null

        echo "IVALDI_EMITTERS_TEST_OK" > $out
      '';

    mkZeroPersonalLeakCheck = pkgs:
      pkgs.runCommand "ivaldi-zero-personal-leak-check" {nativeBuildInputs = [pkgs.gnugrep];} ''
        set -euo pipefail
        if grep -RInE 'astrolabe|antikythera|adje\.app|nixconf|skidbladnir|x240|aky-pull' ${rootDir} ${emittersSrc}; then
          echo "ERROR: Personal fleet identifier leaked into reusable L2 Ivaldi library!" >&2
          exit 1
        fi
        echo "IVALDI_ZERO_PERSONAL_LEAKS_OK" > $out
      '';

    vmTestsLib = {
      offlineBoot = import ./tests/vm/offline-boot.nix;
      pullRollback = import ./tests/vm/pull-rollback.nix;
      sigkillSpoolAndStorage = import ./tests/vm/sigkill-spool-and-storage.nix;
    };
  in {
    lib = {
      inherit rootDir agentsDir profilesDir schemasDir policiesDir;
      vmTests = vmTestsLib;
    };

    packages = forAllSystems ({
      system,
      pkgs,
    }:
      (ivaldiSelf.standalonePackages system)
      // {
        emit-sops = mkEmitter pkgs "sops" "sops/main.py";
        emit-tailscale = mkEmitter pkgs "tailscale" "tailscale/main.py";
        emit-nats = mkEmitter pkgs "nats" "nats/main.py";
      });

    devShells = forAllSystems ({system, ...}: ivaldiSelf.devShells system);

    checks = forAllSystems ({
      system,
      pkgs,
    }:
      {
        synthetic-fleet-check = mkSyntheticFleetCheck system pkgs;
        s1-erg-l2-equiv = mkS1EquivCheck system pkgs;
        emitters-test = mkEmittersTest system pkgs;
        zero-personal-leak-check = mkZeroPersonalLeakCheck pkgs;
        nix-fmt = pkgs.runCommand "ivaldi-nix-fmt" {nativeBuildInputs = [pkgs.alejandra];} ''
          alejandra --check ${nixFilesSrc}
          echo "ALEJANDRA_OK" > $out
        '';
      }
      // lib.optionalAttrs (system == "x86_64-linux") {
        vm-offline-boot = vmTestsLib.offlineBoot {inherit pkgs lib inputs;};
        vm-pull-rollback = vmTestsLib.pullRollback {inherit pkgs lib inputs;};
        vm-sigkill-spool-and-storage = vmTestsLib.sigkillSpoolAndStorage {inherit pkgs lib inputs;};
      });

    formatter = forAllSystems ({pkgs, ...}: pkgs.alejandra);
  };
}
