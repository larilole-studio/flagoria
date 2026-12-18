#!/usr/bin/env python3
"""Keep map drafts out of the running clock and the editor's direct writes."""

from pathlib import Path
import re


CHECKS = {
    "Scripts/ui/MapAdminPanel.gd": re.compile(r"\bMapGen\.params\b|MapGen[\"']\)\.params\b"),
    "Scripts/mechanics/day_night/day_night.gd": re.compile(r"\bMapGen\b|\bmap_gen\.params\b"),
}


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    failed = False
    for filename, forbidden in CHECKS.items():
        for number, line in enumerate((root / filename).read_text().splitlines(), 1):
            if forbidden.search(line.partition("#")[0]):
                print(f"{filename}:{number}: use the draft or host clock API")
                failed = True
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
