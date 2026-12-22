#!/usr/bin/env python3
"""Reject RPC entry points and sends in the audited presentation scripts."""

from pathlib import Path
import re


RPC = re.compile(r"@rpc\s*\(|\brpc(?:_id)?\s*\(|\.rpc(?:_id)?\b")
SCRIPTS = (
    "Scripts/ui/building_alerts.gd",
    "Scripts/ui/production_upgrade_popup.gd",
)


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    failed = False
    for filename in SCRIPTS:
        path = root / filename
        if not path.is_file():
            print(f"{filename}: presentation script is missing")
            failed = True
            continue
        for number, line in enumerate(path.read_text().splitlines(), 1):
            if RPC.search(line.partition("#")[0]):
                print(f"{filename}:{number}: handle multiplayer requests in the gameplay module")
                failed = True
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
