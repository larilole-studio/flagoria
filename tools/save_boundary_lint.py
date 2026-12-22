#!/usr/bin/env python3
"""Enforce menu-independent world save capture."""

from pathlib import Path
import re


CHECKS = {
    "Scripts/saves/player_save.gd": (r"CanvasLayer|MapChart",),
    "Scripts/shell/ingame_menu.gd": (
        r"\b(WorldSave\.new|PlayerSave\.capture|StructureSaves\.to_changes|capture_save\()",
    ),
    "Scripts/mechanics/structures/structure_saves.gd": (r"\._castle_front\b|\bstructures_for_sync\(",),
}


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    failed = False
    for filename, rules in CHECKS.items():
        for number, line in enumerate((root / filename).read_text().splitlines(), 1):
            if any(re.search(rule, line.partition("#")[0]) for rule in rules):
                print(f"{filename}:{number}: keep world capture behind the save boundary")
                failed = True
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
