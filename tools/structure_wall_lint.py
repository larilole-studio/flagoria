#!/usr/bin/env python3
"""Check that Cities and raids use the shared structure-wall rule."""

from pathlib import Path
import re


FUNCTIONS = {
    "Scripts/mechanics/conquest/cities.gd": {"_is_barrier"},
    "Scripts/mechanics/mobs/raid_step.gd": {"_kind", "_structure_wall"},
}
FUNCTION = re.compile(r"^(?:static )?func (\w+)\(")
PREFIX_TEST = re.compile(r"""\.begins_with\s*\(\s*["'](?:WALL_|PALISADE_)["']""")


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    failed = False
    for filename, checked in FUNCTIONS.items():
        current = ""
        for number, line in enumerate((root / filename).read_text().splitlines(), 1):
            if declaration := FUNCTION.match(line):
                current = declaration[1]
            if current in checked and PREFIX_TEST.search(line.partition("#")[0]):
                print(f"{filename}:{number}: use the shared structure-wall query")
                failed = True
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
