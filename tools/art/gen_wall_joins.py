#!/usr/bin/env python3
"""Draw native-size wall join pieces with the wall atlas palettes."""

from PIL import Image, ImageDraw

from gen_stone_wall_tiles import ATLAS, COLORS

SIZE = 12
AXES = ((1, 0), (1, 1), (0, 1), (-1, 1))


def piece(axis, colors):
    dx, dy = axis
    # A two-pixel step along the axis. Give diagonal pieces their own footprint.
    length = 2 if dx and dy else 3

    def face(width, drop):
        return [
            (6 + along * dx - across * dy, 5 + along * dy + across * dx + drop)
            for along, across in (
                (-length, -width), (length, -width), (length, width), (-length, width)
            )
        ]

    image = Image.new("RGBA", (SIZE, SIZE))
    draw = ImageDraw.Draw(image)
    width = 2 if dx and dy else 3
    draw.polygon(face(width, 2), fill=colors[2], outline=COLORS["outline"])
    draw.polygon(face(width, 0), fill=colors[1], outline=COLORS["outline"])
    first, last = face(width - 1, 0)[:2]
    draw.line(
        (first[0] + dx, first[1] + dy, last[0] - dx, last[1] - dy),
        fill=colors[0],
    )
    return image


def main():
    sheet = Image.new("RGBA", (SIZE * len(AXES), SIZE * 2))
    for row, names in enumerate((("wood_light", "wood", "wood_dark"), ("light", "stone", "dark"))):
        colors = [COLORS[name] for name in names]
        for col, axis in enumerate(AXES):
            sheet.paste(piece(axis, colors), (col * SIZE, row * SIZE))
    sheet.save(ATLAS.with_name("wall_join_pieces.png"), optimize=True)


if __name__ == "__main__":
    main()
