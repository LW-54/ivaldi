# Ivaldi — thin zero-logic developer shortcuts (all real logic lives in `baugr`, `verft`, and `nix`)

default:
    @just --list

# Fast (< 5 ms) strict ERG-L2 contract + Cedar policy verification on synthetic fleet
check-fast:
    baugr --strict-schemas --root . --root tests/synthetic-fleet check

# Verify bit-for-bit S1 Rust (baugr) == Pure-Nix (verft realize.nix) equivalence
equiv:
    nix build --no-link -L .#checks.x86_64-linux.s1-erg-l2-equiv

# Run all 3 KVM QEMU fault-injection VM gates (A-006 offline boot, A-008 pull rollback, SIGKILL spool)
vm:
    nix build --no-link -L .#checks.x86_64-linux.vm-offline-boot .#checks.x86_64-linux.vm-pull-rollback .#checks.x86_64-linux.vm-sigkill-spool-and-storage

# Run full hermetic flake verification suite
check:
    nix flake check -L

# Format all Nix files
fmt:
    alejandra flake.nix agents/ tests/
