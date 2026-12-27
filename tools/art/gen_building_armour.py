"""Draw Castle and Barracks upgrade sprites with the gatehouse team palette.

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
    STONE,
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


def battlement(draw, left, y, teeth):
    right = left + teeth * 6 - 2
    rect(draw, left, y, right, y + 4, INK)
    rect(draw, left + 1, y + 1, right - 1, y + 2, STONE)
    rect(draw, left + 1, y + 3, right - 1, y + 3, DARK)
    for x in range(left, right, 6):
        rect(draw, x, y - 4, x + 4, y + 1, INK)
        rect(draw, x + 1, y - 3, x + 3, y, STONE)
        rect(draw, x + 1, y - 3, x + 3, y - 3, LIGHT)
        draw.point((x + 3, y), fill=DARK)


def castle():
    with Image.open(OUT / "castle_a_blue.png") as original:
        image = original.convert("RGBA")
    draw = ImageDraw.Draw(image)
    battlement(draw, 16, 86, 4)
    battlement(draw, 72, 84, 4)
    battlement(draw, 34, 96, 7)
    shield(draw, 26, 96)
    shield(draw, 82, 96)
    for left, right in ((47, 53), (55, 61)):
        for y in (105, 110):
            rect(draw, left, y, right, y + 1, DARK)
            draw.line((left, y, right, y), fill=STONE)
            draw.point((left + 1, y), fill=LIGHT)
    return image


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
    for kind, blue in (("castle", castle()), ("barracks", barracks())):
        pixels = blue.get_flattened_data()
        for team, colours in (("blue", {}), ("red", RED_TEAM), ("neutral", NEUTRAL)):
            sprite = Image.new("RGBA", blue.size)
            sprite.putdata([colours.get(pixel, pixel) for pixel in pixels])
            sprite.save(OUT / f"{kind}_armour_{team}.png")


if __name__ == "__main__":
    main()
