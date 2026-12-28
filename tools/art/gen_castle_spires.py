"""Draw the Grand Royal Spire castle tiers at their in-game footprint.

Run from the repo root with python3 tools/art/gen_castle_spires.py.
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
    SHADOW,
    SIZE,
    STONE,
    WOOD_LIGHT,
    arch,
    cone,
    masonry,
    plinth,
    rect,
    stair,
    textile,
    window,
)


def spire(draw, x, tip, eave, width, tall):
    left, right = x - width // 2, x + width // 2
    masonry(draw, left, eave, right, 118, side=width // 4, phase=x)
    window(draw, x - 3, eave + 9)
    for y in (eave + 5, 107, 115):
        rect(draw, left, y, right, y + 2, INK)
        draw.line((left + 1, y + 1, right - 1, y + 1), fill=LIGHT)
    half = width // 2 + 3
    cone(draw, x, tip, eave, half)
    draw.line((x - half + 1, eave, x + half - 1, eave), fill=GOLD)
    draw.line((x - half + 1, eave, x - 1, eave), fill=GOLD_LIGHT)
    if tall:
        draw.line((x - half + 3, eave + 2, x + half - 3, eave + 2), fill=GOLD)
    height = eave - tip
    for rise in range(2, height - 1):
        inset = (half - 2) * rise // height + 2 * (rise >= height - 4)
        if inset > 0 and rise % 3 != 0:
            draw.point((x - inset, tip + rise), fill=GOLD if tall else WOOD_LIGHT)


def pennant(draw, x, y, grand):
    fly = 25 if grand else 20
    drop = 11 if grand else 8
    rect(draw, x - 1, y + 1, x + 1, y + 17, INK)
    draw.line((x, y + 1, x, y + 16), fill=GOLD)
    draw.point((x, y), fill=GOLD_LIGHT)
    draw.polygon(
        [
            (x + 1, y + 2),
            (x + 6, y + 2),
            (x + fly // 2, y + 5),
            (x + fly, y + 4),
            (x + fly - 5, y + 8),
            (x + fly, y + drop + 3),
            (x + fly // 2, y + drop + 4),
            (x + 6, y + drop),
            (x + 1, y + drop),
        ],
        fill=BLUE,
        outline=INK,
    )
    draw.line(
        [(x + 2, y + 3), (x + 6, y + 3), (x + fly // 2, y + 6), (x + fly - 2, y + 5)],
        fill=BLUE_LIGHT,
    )
    draw.line((x + 5, y + 4, x + 5, y + drop - 1), fill=GOLD)
    draw.line((x + 3, y + 6, x + 7, y + 6), fill=GOLD_LIGHT)


def armored_gate(draw, sill, grand):
    x = 54
    width, height = (25, 28) if grand else (21, 22)
    arch(draw, x, sill, width, height)
    half = width // 2
    left, right, top = x - half - 1, x + half + 1, sill - height
    draw.line(
        [
            (left, sill - 2), (left, top + 8), (left + 3, top + 4),
            (x - 2, top + 1), (x + 2, top + 1),
            (right - 3, top + 4), (right, top + 8), (right, sill - 2),
        ],
        fill=GOLD,
    )
    draw.line((left, top + 10, left, sill - 4), fill=GOLD_LIGHT)
    for y in ((sill - 15, sill - 6) if grand else (sill - 8,)):
        rect(draw, left + 2, y, right - 2, y + 2, INK)
        draw.line((left + 2, y + 1, right - 2, y + 1), fill=DARK)
        for rivet in (left + 4, x - 3, x + 3, right - 4):
            draw.point((rivet, y + 1), fill=GOLD if grand else LIGHT)


def draw_castle(draw, grand):
    plinth(draw, 8 if grand else 13, 101 if grand else 97, 112, 2, setback=4)
    masonry(draw, 20, 91 if grand else 99, 88, 118, side=5, phase=3)
    spire(draw, 54, 18 if grand else 27, 49 if grand else 58, 38 if grand else 32, grand)
    pennant(draw, 54, 1 if grand else 10, grand)
    sides = (20, 88) if grand else (24, 84)
    for x in sides:
        spire(draw, x, 27 if grand else 40, 65 if grand else 72, 22 if grand else 18, grand)
    textile(draw, 54, 57 if grand else 66, banner=True)
    for x in sides:
        textile(draw, x, 88 if grand else 94)
        draw.point((x - 4, 93 if grand else 99), fill=LIGHT)
        draw.point((x + 4, 93 if grand else 99), fill=LIGHT)
    left, right, top = (36, 72, 80) if grand else (38, 70, 88)
    masonry(draw, left, top, right, 118, side=5, phase=5)
    rect(draw, left - 1, top, right + 1, top + 3, INK)
    draw.line((left, top + 1, right, top + 1), fill=GOLD)
    draw.line((left + 1, top + 2, right - 1, top + 2), fill=SHADOW)
    armored_gate(draw, 118, grand)
    stair(draw, 54, 118, 3, width=28 if grand else 24)
    if grand:
        for x in (11, 34, 74, 97):
            rect(draw, x - 1, 107, x + 1, 122, DARK)
            draw.line((x - 1, 110, x - 1, 121), fill=STONE)
            draw.point((x, 118), fill=LIGHT)


def main():
    for tier in (2, 3):
        blue = Image.new("RGBA", SIZE)
        draw_castle(ImageDraw.Draw(blue), grand=tier == 3)
        pixels = blue.get_flattened_data()
        for team, colours in (("blue", {}), ("red", RED_TEAM), ("neutral", NEUTRAL)):
            sprite = Image.new("RGBA", SIZE)
            sprite.putdata([colours.get(pixel, pixel) for pixel in pixels])
            sprite.save(OUT / f"castle_spire_{tier}_{team}.png")


if __name__ == "__main__":
    main()
