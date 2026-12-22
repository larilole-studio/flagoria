#!/usr/bin/env python3
"""Reject selected calls through private world and ownership state."""

from pathlib import Path
import re


CHECKS = {
    "Scripts/mechanics/conquest/cities.gd": (
        r"\._walls\b",
        r"\._structures\.(?:placements|has_cell|object_at)\b",
    ),
    "Scripts/net/owned_state.gd": (r"\._walls\b", r"\._structures\b"),
    "Scripts/net/player_sessions.gd": (r"\._rebind_owner\b",),
    "Scripts/mechanics/mobs/raid_step.gd": (
        r"\._walls\.(?:damage|erase_cells)\b",
        r"\._structures\b",
    ),
}


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    failed = False
    for filename, rules in CHECKS.items():
        for number, line in enumerate((root / filename).read_text().splitlines(), 1):
            if any(re.search(rule, line.partition("#")[0]) for rule in rules):
                print(f"{filename}:{number}: use the public world or ownership operation")
                failed = True
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
