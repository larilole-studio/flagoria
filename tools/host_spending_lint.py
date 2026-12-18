#!/usr/bin/env python3
"""Reject client balance reports in host spending paths."""

from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[1]
SPENDING_PATHS = (
    "building/structure_requests.gd",
    "npcs/soldier_requests.gd",
    "npcs/trader_post.gd",
    "interact/interaction.gd",
    "trees/inventory.gd",
)
CLIENT_BALANCE = re.compile(r"\b(?:reported(?:_wood)?|processed_charges)\b")


def main() -> int:
    failed = False
    for path in SPENDING_PATHS:
        script = ROOT / "Scripts/mechanics" / path
        for line_number, line in enumerate(script.read_text().splitlines(), 1):
            if CLIENT_BALANCE.search(line.partition("#")[0]):
                print(f"{script.relative_to(ROOT)}:{line_number}: use the host spending ledger")
                failed = True
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
