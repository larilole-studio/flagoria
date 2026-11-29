#!/usr/bin/env python3
"""Draw the plank junctions in the atlas. Requires Pillow."""

import re

from PIL import Image

from gen_stone_wall_tiles import ATLAS, ROOT

DIRECTIONS = {"N": (0, -1), "E": (1, 0), "S": (0, 1), "W": (-1, 0)}
COLORS = {
    "outline": "#2a2238",
    "wood_light": "#e0a96b",
    "wood": "#b06f3c",
    "wood_dark": "#74452a",
    "nail": "#5b6270",
}
WATER = "#4a8fd6"
TILE = 16


def junction(arms, horizontal, vertical):
    image = Image.new("RGBA", (TILE, TILE))

    def deck(x, y):
        return (
            2 <= x <= 13 and (2 <= y <= 13 or y < 2 and "N" in arms or y > 13 and "S" in arms)
            or 2 <= y <= 13 and (x < 2 and "W" in arms or x > 13 and "E" in arms)
        )

    for y in range(TILE):
        for x in range(TILE):
            if not deck(x, y):
                continue
            scores = [
                (dx * (x - 7.5) + dy * (y - 7.5), direction)
                for direction, (dx, dy) in DIRECTIONS.items()
                if direction in arms
            ]
            score, direction = max(scores)
            miter = sum(value == score for value, _ in scores) > 1
            u, v = (x, y) if direction in "EW" else (y, x)
            if any(not deck(x + dx, y + dy) for dx, dy in DIRECTIONS.values()):
                color = "outline"
            elif not deck(x, y + 2) or u % 4 == 3 or miter:
                color = "wood_dark"
            elif u % 4 == 0 or v == 3:
                color = "wood_light"
            elif u % 4 == 1 and v in (5, 10):
                color = "nail"
            else:
                color = "wood"
            image.putpixel((x, y), tuple(bytes.fromhex(COLORS[color][1:])) + (255,))

    # Match the existing straight piece at every connected tile edge.
    for direction in arms:
        edge = 0 if direction in "NW" else TILE - 1
        for axis in range(TILE):
            xy = (axis, edge) if direction in "NS" else (edge, axis)
            straight = vertical if direction in "NS" else horizontal
            image.putpixel(xy, straight.getpixel(xy))
    return image


def cell(atlas, x, y):
    return atlas.crop((TILE * x, TILE * y, TILE * (x + 1), TILE * (y + 1)))


def main():
    spec = (ROOT / "Scripts/world/bridge_junction_tiles.gd").read_text()
    masks = [int(value) for value in re.search(r"MASKS := \[([0-9, ]+)\]", spec)[1].split(",")]
    coords = re.search(r"const CELLS := \[(.*?)\]", spec, re.S)[1]
    cells = [(int(x), int(y)) for x, y in re.findall(r"Vector2i\((\d+), (\d+)\)", coords)]
    with Image.open(ATLAS) as source:
        atlas = source.convert("RGBA")
    horizontal, vertical = cell(atlas, 8, 15), cell(atlas, 9, 15)
    for (column, row), mask in zip(cells, masks, strict=True):
        arms = [direction for bit, direction in enumerate(DIRECTIONS) if mask & (1 << bit)]
        overlay = junction(arms, horizontal, vertical)
        water = Image.new("RGBA", overlay.size, WATER)
        water.alpha_composite(overlay)
        atlas.paste(overlay, (TILE * column, TILE * row))
        atlas.paste(water, (TILE * column, TILE * (row + 2)))
    atlas.save(ATLAS, optimize=True)


if __name__ == "__main__":
    main()
