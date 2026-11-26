#!/usr/bin/env python3
"""Stateless Unix emitter: `baugr project read-secret --json | ivaldi-emit-sops`.

Compiles a Cedar `read-secret` authorization matrix (`{ principal: [resource...] }`)
plus a recipient key map (`{ principal: "age1..." }` and optional `"breakglass": [...]`)
into a deterministic `.sops.yaml` (or audits an existing `.sops.yaml` for zero drift).
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


def build_sops_yaml(
    matrix: dict[str, list[str]],
    keys_map: dict[str, str | list[str]],
    path_template: str,
    breakglass_key: str,
) -> str:
    raw_bg = keys_map.get(breakglass_key, [])
    bg_keys: list[str] = [raw_bg] if isinstance(raw_bg, str) else list(raw_bg)

    resource_to_recipients: dict[str, set[str]] = {}
    for principal, resources in sorted(matrix.items()):
        key_val = keys_map.get(principal)
        principal_keys: list[str]
        if key_val is None:
            principal_keys = [f"age1placeholder-{principal}"]
        elif isinstance(key_val, str):
            principal_keys = [key_val]
        else:
            principal_keys = list(key_val)

        for res in resources:
            recipients = resource_to_recipients.setdefault(res, set(bg_keys))
            recipients.update(principal_keys)

    lines = [
        "# Generated deterministically by `ivaldi-emit-sops` from `baugr project read-secret --json`.",
        "# Do not edit manually; regenerate from Cedar policies.",
        "creation_rules:",
    ]

    if bg_keys:
        lines.append("  - path_regex: ^secrets/recovery\\.sops\\.yaml$")
        lines.append("    key_groups:")
        lines.append("      - age:")
        for k in sorted(set(bg_keys)):
            lines.append(f"          - {k}")

    for res in sorted(resource_to_recipients):
        regex = path_template.format(resource=res)
        lines.append(f"  - path_regex: {regex}")
        lines.append("    key_groups:")
        lines.append("      - age:")
        for k in sorted(resource_to_recipients[res]):
            lines.append(f"          - {k}")

    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="ivaldi-emit-sops",
        description="Compile `baugr project read-secret --json` stdin into deterministic `.sops.yaml`.",
    )
    parser.add_argument(
        "--keys",
        type=Path,
        help="Optional JSON file mapping principal IDs (and optional `breakglass`) to age public keys.",
    )
    parser.add_argument(
        "--path-template",
        default=r"^secrets/{resource}\.sops\.yaml$",
        help="Python format template for `path_regex` (default: ^secrets/{resource}\\.sops\\.yaml$).",
    )
    parser.add_argument(
        "--breakglass-key",
        default="breakglass",
        help="Key name inside --keys JSON holding always-included offline break-glass age keys.",
    )
    parser.add_argument(
        "--audit",
        type=Path,
        help="Compare generated `.sops.yaml` against an existing file and exit non-zero on drift.",
    )
    args = parser.parse_args(argv)

    try:
        matrix = json.load(sys.stdin)
    except json.JSONDecodeError as exc:
        print(f"ivaldi-emit-sops error: invalid JSON on stdin: {exc}", file=sys.stderr)
        return 2

    if not isinstance(matrix, dict):
        print("ivaldi-emit-sops error: expected JSON object mapping principal -> [resources]", file=sys.stderr)
        return 2

    keys_map: dict[str, str | list[str]] = {}
    if args.keys is not None:
        keys_map = json.loads(args.keys.read_text(encoding="utf-8"))

    rendered = build_sops_yaml(matrix, keys_map, args.path_template, args.breakglass_key)

    if args.audit is not None:
        existing = args.audit.read_text(encoding="utf-8") if args.audit.exists() else ""
        if existing != rendered:
            print(f"ivaldi-emit-sops drift detected in {args.audit}", file=sys.stderr)
            return 3
        print(f"sops-audit ok: {args.audit} matches Cedar read-secret matrix", file=sys.stderr)
        return 0

    sys.stdout.write(rendered)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
