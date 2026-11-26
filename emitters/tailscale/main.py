#!/usr/bin/env python3
"""Stateless Unix emitter: `baugr project mesh-connect --json | ivaldi-emit-tailscale`.

Compiles a Cedar `mesh-connect` authorization matrix (`{ principal: [mesh_service...] }`)
into a deterministic, default-deny Tailscale `policy.hujson` (ADR-0012 / ADR-0017).
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


DEFAULT_PORTS: dict[str, str] = {
    "obs-ingest": "tag:obs:9428",
    "nats-broker": "tag:nats:4222",
    "niks3-upload": "tag:cache:5751",
}


def build_tailscale_policy(
    matrix: dict[str, list[str]],
    port_map: dict[str, str],
    admin_group: str,
) -> dict[str, object]:
    service_to_sources: dict[str, set[str]] = {}
    all_tags: set[str] = set()

    for principal, services in sorted(matrix.items()):
        src_tag = f"tag:{principal}"
        all_tags.add(src_tag)
        for svc in services:
            dst = port_map.get(svc, f"tag:{svc}:*")
            dst_tag = dst.rsplit(":", 1)[0]
            if dst_tag.startswith("tag:"):
                all_tags.add(dst_tag)
            service_to_sources.setdefault(dst, set()).add(src_tag)

    tag_owners = {tag: [admin_group] for tag in sorted(all_tags)}

    acls: list[dict[str, object]] = [
        {
            "action": "accept",
            "src": [admin_group],
            "dst": ["*:*"],
        }
    ]
    for dst in sorted(service_to_sources):
        acls.append(
            {
                "action": "accept",
                "src": sorted(service_to_sources[dst]),
                "dst": [dst],
            }
        )

    ssh_rules = [
        {
            "action": "check",
            "src": [admin_group],
            "dst": ["autogroup:self", *sorted(all_tags)],
            "users": ["autogroup:nonroot"],
        }
    ]

    return {
        "tagOwners": tag_owners,
        "acls": acls,
        "ssh": ssh_rules,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="ivaldi-emit-tailscale",
        description="Compile `baugr project mesh-connect --json` stdin into deterministic Tailscale policy JSON.",
    )
    parser.add_argument(
        "--ports",
        type=Path,
        help="Optional JSON file mapping mesh:service resource IDs to Tailscale `tag:<dst>:<port>` targets.",
    )
    parser.add_argument(
        "--admin-group",
        default="autogroup:admin",
        help="Tailscale owner/admin group for tagOwners and admin access.",
    )
    args = parser.parse_args(argv)

    try:
        matrix = json.load(sys.stdin)
    except json.JSONDecodeError as exc:
        print(f"ivaldi-emit-tailscale error: invalid JSON on stdin: {exc}", file=sys.stderr)
        return 2

    if not isinstance(matrix, dict):
        print("ivaldi-emit-tailscale error: expected JSON object mapping principal -> [services]", file=sys.stderr)
        return 2

    port_map = dict(DEFAULT_PORTS)
    if args.ports is not None:
        port_map.update(json.loads(args.ports.read_text(encoding="utf-8")))

    doc = build_tailscale_policy(matrix, port_map, args.admin_group)
    sys.stdout.write(json.dumps(doc, indent=2, sort_keys=False) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
