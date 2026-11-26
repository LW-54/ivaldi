# Ivaldi

**Optional Reusable Promise-Theory Agent Library, Platform Schemas, Stateless Policy Emitters & KVM Fault-Injection Gates (`ADR-0017` Layer L2).**

> [`baugr`](https://github.com/LW-54/baugr) (L0 math) -> [`verft`](https://github.com/LW-54/verft) (L1 Nix/Linux engine) -> **`ivaldi` (L2 optional library)** -> personal fleet (L3)

Like `hjem-rum` sits atop `hjem`, `ivaldi` is **100% optional**: it contains **zero** personal hostnames, domains, secrets, or composability barriers. Any L3 fleet composes `ivaldi` and bespoke personal agents in one flat fractal namespace (`roots = [ ivaldi.lib.rootDir ./. ]`).

```mermaid
flowchart LR
  subgraph L0["L0: baugr"]
    B["ERG-L2 + SST γ(3,4) + Cedar"]
  end
  subgraph L1["L1: verft"]
    V["realize.nix + verft-pull + verft-cap"]
  end
  subgraph L2["L2: ivaldi (this repo)"]
    S["schemas/promises.toml (39 types)"]
    P["policies/platform.toml (6 Cedar planes)"]
    A["46 reusable agents + profiles/"]
    E["emitters/{sops,tailscale,nats}"]
    K["KVM QEMU fault-injection gates"]
  end
  subgraph L3["L3: your fleet"]
    F["hosts + actors + personal agents + secrets"]
  end
  L0 --> L2
  L1 --> L2
  L2 --> L3
```

## What's Included

| Surface | Contents |
| :--- | :--- |
| **`schemas/promises.toml`** | `strict = true` catalog of 39 typed platform promises (`http:route`, `state:persist`, `state:backup`, `state:squota`, `secret:sops`, `cap:privilege`, `mesh:service`, `nats:claim`, `obs:ingest`, `dev:shell`, etc.). |
| **`policies/platform.toml`** | 6 Cedar `auth_bindings` (`read-secret`, `assume-capability`, `admit-agent`, `mesh-connect`, `nats-queue`, `obs-query`), CALM monotonicity, and split-horizon invariants. |
| **`profiles/`** | Transparent `P-Dual` bundles (`base-server`, `base-workstation`). |
| **`agents/` (46 agents)** | Flat logical fractal library with non-piercing `interior.nix` modules: `substrates/` (EFI with `bootCounting`, ISO, RPi, WSL, impermanence, Btrfs `squota`/btrbk, LUKS, `hjem`), `trust/` (SOPS + 6 capability grants), `mesh/` (Tailscale, decoupled `caddy-public` & `caddy-mesh`), `gitops/` (`verft-pull`, `niks3`, `harmonia`), `storage/` (Restic WORM, `git-annex`), `compute/` (NATS JetStream hub & worker), `obs/` (Fluent Bit WAL, VictoriaMetrics/Logs/Traces, `vmalert`, Perses, DuckDB Parquet), `apps/` (LLDAP, Authelia, Vaultwarden, ntfy, mdBook, `W-Std` Git), `dev/` (`default`, `rust`, `nix`, `docs`, `formal`). |
| **`emitters/`** | Zero-dependency Python 3 Unix filters (`stdin` JSON -> `stdout`): `ivaldi-emit-sops` (with `--audit` drift check), `ivaldi-emit-tailscale`, `ivaldi-emit-nats`. |
| **`lib.vmTests`** | Reusable KVM QEMU fault-injection NixOS tests (`offlineBoot`, `pullRollback`, `sigkillSpoolAndStorage`). |

## Usage in a Downstream Fleet (L3)

```nix
realized = verft.lib.realize {
  inherit inputs;
  roots = [ ivaldi.lib.rootDir ./. ]; # single barrier-free fractal namespace
  fleetRoot = "fleet";
};
```

```bash
# Verify schemas + promises + SST + Cedar across Ivaldi + your fleet (< 10 ms)
baugr --strict-schemas --root ./ivaldi --root . check

# Pipe Cedar policy projections straight into stateless Unix emitters
baugr --json --root ./ivaldi --root . project read-secret  | ivaldi-emit-sops --keys keys.json
baugr --json --root ./ivaldi --root . project mesh-connect | ivaldi-emit-tailscale
baugr --json --root ./ivaldi --root . project nats-queue   | ivaldi-emit-nats
```

## Formal Verification Pillar (`F2`)

`nix flake check -L` executes **8 hermetic gates**:

1. `synthetic-fleet-check` — strict `baugr check`, SST impact cone, `baugr-doc` catalog generation, 6-plane Cedar projections, and 4 adversarial negative `baugr explain` proofs.
2. `s1-erg-l2-equiv` — **0-byte diff** between Rust `baugr` and Pure-Nix `verft.lib.realize` across all 55 agents & 11 closed superagents, plus full `nixosConfigurations` realization (`x86_64-linux` + `aarch64-linux`), `W-Std` `git`, and 3 `devShells`.
3. `emitters-test` — end-to-end pipes into `ivaldi-emit-{sops,tailscale,nats}` including `--audit` drift failure and least-privilege assertions.
4. `zero-personal-leak-check` — mechanical guard verifying zero personal hostnames/domains/secrets in L2.
5. `nix-fmt` — `alejandra --check`.
6. `vm-offline-boot` (`A-006`) — KVM QEMU offline boot + live `systemctl stop tailscaled` proving zero `tailscaled` coupling on `caddy-public` -> `vaultwarden` / `ntfy-sh` / `sshd`.
7. `vm-pull-rollback` (`A-008`) — KVM QEMU live `verft-pull` TUF verification, forged key rejection, failing-probe atomic rollback, full VM reboot crash-loop immunity, mid-switch crash recovery, and offline Human Root override.
8. `vm-sigkill-spool-and-storage` — KVM QEMU real Fluent Bit filesystem WAL surviving `kill -9` (with source log deleted) to deliver 50/50 events once collector returns, plus Restic WORM (`keepDaily > wormLockDays`) and Btrfs `squota`.
