#!/usr/bin/env python3
"""Append transparent grass and marsh fringes for sand to the Reed Marsh atlas.

Run from the repo root with Pillow. The four original variants share an edge
silhouette, so only the first variant of each mask supplies the fringe pixels.
"""
from pathlib import Path

from PIL import Image

ATLAS = Path("art/flagoria/reed_marsh.png")
TILE = 16
COLUMNS = 16
MARSH_ROWS = 12
MASKS = 47
# Reed Marsh's three authored grass edge colors, from the rim to the bank.
BANK = ((90, 133, 68), (101, 164, 73), (111, 191, 58))
MARSH = ((117, 129, 83), (80, 122, 96), (66, 107, 87))


def main() -> None:
    base = Image.open(ATLAS).convert("RGBA").crop((0, 0, COLUMNS * TILE, MARSH_ROWS * TILE))
    fringe_rows = (MASKS + COLUMNS - 1) // COLUMNS
    atlas = Image.new("RGBA", (base.width, base.height + 2 * fringe_rows * TILE))
    atlas.paste(base, (0, 0))
    marsh_colors = dict(zip(BANK, MARSH))
    for index in range(1, MASKS):
        source_x = (index * 4 % COLUMNS) * TILE
        source_y = (index * 4 // COLUMNS) * TILE
        target_x = (index % COLUMNS) * TILE
        target_y = base.height + (index // COLUMNS) * TILE
        for y in range(TILE):
            for x in range(TILE):
                color = base.getpixel((source_x + x, source_y + y))[:3]
                if color in marsh_colors:
                    atlas.putpixel((target_x + x, target_y + y), (*color, 255))
                    atlas.putpixel(
                        (target_x + x, target_y + fringe_rows * TILE + y),
                        (*marsh_colors[color], 255),
                    )
    atlas.save(ATLAS)


if __name__ == "__main__":
    main()
