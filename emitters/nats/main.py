#!/usr/bin/env python3
"""Stateless Unix emitter: `baugr project nats-queue --json | ivaldi-emit-nats`.

Compiles a Cedar `nats-queue` authorization matrix (`{ principal: [nats_claim...] }`)
into a deterministic least-privilege NATS JetStream authorization config JSON (ADR-0014 / ADR-0017).
"""

from __future__ import annotations

import argparse
import json
import sys


def permissions_for_claims(claims: list[str]) -> dict[str, dict[str, list[str]]]:
    pub: set[str] = set()
    sub: set[str] = set()
    for claim in claims:
        if claim == "nats-hub" or "hub" in claim:
            pub.add("$JS.>")
            pub.add("jobs.>")
            sub.add("$JS.>")
            sub.add("jobs.>")
        elif claim == "nats-submitter" or "submit" in claim:
            pub.add("jobs.submit.>")
            pub.add("$JS.API.STREAM.INFO.JOBS")
            sub.add("_INBOX.>")
            sub.add("jobs.result.>")
        elif claim == "nats-worker" or "worker" in claim:
            # Strict worker-only least privilege: workers can fetch & ack jobs, NEVER submit new jobs!
            pub.add("jobs.ack.>")
            pub.add("jobs.result.>")
            pub.add("$JS.ACK.>")
            pub.add("$JS.API.CONSUMER.MSG.NEXT.JOBS.>")
            sub.add("jobs.work.>")
            sub.add("_INBOX.>")
    return {
        "publish": {"allow": sorted(pub)},
        "subscribe": {"allow": sorted(sub)},
    }


def build_nats_auth(matrix: dict[str, list[str]]) -> dict[str, object]:
    users = []
    for principal, claims in sorted(matrix.items()):
        users.append(
            {
                "user": principal,
                "claims": sorted(set(claims)),
                "permissions": permissions_for_claims(claims),
            }
        )
    return {
        "jetstream": True,
        "authorization": {
            "default_permissions": {
                "publish": {"deny": [">"]},
                "subscribe": {"deny": [">"]},
            },
            "users": users,
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="ivaldi-emit-nats",
        description="Compile `baugr project nats-queue --json` stdin into deterministic NATS RBAC JSON.",
    )
    parser.parse_args(argv)

    try:
        matrix = json.load(sys.stdin)
    except json.JSONDecodeError as exc:
        print(f"ivaldi-emit-nats error: invalid JSON on stdin: {exc}", file=sys.stderr)
        return 2

    if not isinstance(matrix, dict):
        print("ivaldi-emit-nats error: expected JSON object mapping principal -> [claims]", file=sys.stderr)
        return 2

    doc = build_nats_auth(matrix)
    sys.stdout.write(json.dumps(doc, indent=2, sort_keys=False) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
