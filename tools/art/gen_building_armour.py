"""Draw the Barracks upgrade sprites with the gatehouse team palette.

Run from the repo root with python3 tools/art/gen_building_armour.py.
"""

from PIL import Image, ImageDraw

from gen_castle_gatehouse import (
    BLUE,
    BLUE_LIGHT,
    DARK,
    GOLD,
    GOLD_LIGHT,
    INK,
    LIGHT,
    NEUTRAL,
    OUT,
    RED_TEAM,
    WOOD,
    WOOD_DARK,
    WOOD_LIGHT,
    masonry,
    rect,
)


def shield(draw, x, y):
    outline = [
        (x - 6, y), (x + 6, y), (x + 6, y + 7), (x + 4, y + 10),
        (x, y + 13), (x - 4, y + 10), (x - 6, y + 7),
    ]
    draw.polygon(outline, fill=DARK, outline=INK)
    draw.line([(x - 5, y + 7), (x - 5, y + 1), (x + 5, y + 1)], fill=LIGHT)
    draw.polygon(
        [(x - 4, y + 2), (x + 4, y + 2), (x + 4, y + 7), (x, y + 11), (x - 4, y + 7)],
        fill=BLUE,
    )
    draw.polygon([(x - 4, y + 2), (x, y + 2), (x, y + 10), (x - 4, y + 7)],
                 fill=BLUE_LIGHT)
    draw.polygon([(x, y + 3), (x + 2, y + 6), (x, y + 9), (x - 2, y + 6)], fill=GOLD)
    draw.point((x, y + 5), fill=GOLD_LIGHT)


def barracks():
    image = Image.new("RGBA", (80, 64))
    draw = ImageDraw.Draw(image)
    rect(draw, 17, 18, 30, 30, INK)
    rect(draw, 18, 19, 29, 29, WOOD_DARK)
    rect(draw, 18, 19, 29, 19, WOOD_LIGHT)
    rect(draw, 18, 21, 19, 29, WOOD)
    rect(draw, 28, 21, 29, 29, WOOD)
    shield(draw, 24, 17)

    masonry(draw, 49, 23, 62, 30, side=3, course=4)
    draw.ellipse((48, 18, 63, 26), fill=INK)
    draw.ellipse((49, 19, 62, 24), fill=DARK)
    draw.ellipse((51, 20, 60, 23), fill="#a54337")
    draw.line((52, 22, 59, 22), fill="#ee7d38")
    draw.line((54, 21, 57, 21), fill=GOLD)
    draw.point((55, 21), fill=GOLD_LIGHT)
    draw.line((61, 19, 59, 22), fill=LIGHT)
    draw.line((61, 18, 62, 17), fill=WOOD_LIGHT)
    return image


def main():
    blue = barracks()
    pixels = blue.get_flattened_data()
    for team, colours in (("blue", {}), ("red", RED_TEAM), ("neutral", NEUTRAL)):
        sprite = Image.new("RGBA", blue.size)
        sprite.putdata([colours.get(pixel, pixel) for pixel in pixels])
        sprite.save(OUT / f"barracks_armour_{team}.png")


if __name__ == "__main__":
    main()
