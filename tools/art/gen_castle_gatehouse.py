"""Draw the Compact Gatehouse and recolour its team cloth.

Run from the repo root with python3 tools/art/gen_castle_gatehouse.py.
"""

from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "art/structures"
SIZE = (112, 128)

INK = "#2a2238"
SHADOW = "#3d3a5c"
LIGHT = "#c9cfd6"
STONE = "#8e97a3"
DARK = "#5b6270"
WOOD = "#b06f3c"
WOOD_DARK = "#74452a"
WOOD_LIGHT = "#e0a96b"
BLUE = "#26439a"
BLUE_LIGHT = "#3b6fe0"
RED = "#992e3e"
RED_LIGHT = "#e04a4a"
GOLD = "#f2b632"
GOLD_LIGHT = "#ffe680"


def rgba(hex_color):
    return (*bytes.fromhex(hex_color[1:]), 255)


NEUTRAL = {rgba(BLUE): rgba(DARK), rgba(BLUE_LIGHT): rgba(STONE)}
RED_TEAM = {rgba(BLUE): rgba(RED), rgba(BLUE_LIGHT): rgba(RED_LIGHT)}


def rect(draw, x0, y0, x1, y1, color):
    if x1 >= x0 and y1 >= y0:
        draw.rectangle((x0, y0, x1, y1), fill=color)


def masonry(draw, left, top, right, bottom, *, side=5, course=5, phase=0):
    draw.rectangle((left, top, right, bottom), fill=DARK, outline=INK)
    face = right - side
    for row, y in enumerate(range(top + 1, bottom, course)):
        low = min(y + course - 2, bottom - 1)
        rect(draw, left + 1, y, face, low, STONE)
        seam = left + 1 + (phase + row * 5) % 9
        for x in range(seam - 9, face + 1, 9):
            rect(draw, max(x + 1, left + 1), y, min(x + 6, face), y, LIGHT)
            if x > left + 1:
                rect(draw, x, y, x, low, DARK)
        if side > 2:
            rect(draw, face + 1, y, right - 1, y, STONE)
    rect(draw, left + 1, top + 1, left + 1, bottom - 1, LIGHT)


def window(draw, x, y):
    draw.line((x + 1, y, x + 3, y), fill=LIGHT)
    draw.polygon([(x, y + 2), (x + 1, y + 1), (x + 2, y + 1),
                  (x + 3, y + 2), (x + 3, y + 7), (x, y + 7)], fill=INK)
    draw.line((x + 1, y + 6, x + 2, y + 6), fill=SHADOW)
    draw.line((x, y + 8, x + 3, y + 8), fill=LIGHT)


def textile(draw, x, y, *, banner=False):
    if banner:
        draw.polygon([(x - 5, y), (x + 5, y), (x + 5, y + 12),
                      (x, y + 16), (x - 5, y + 12)], fill=BLUE, outline=INK)
        draw.polygon([(x - 4, y + 1), (x, y + 1), (x, y + 14),
                      (x - 4, y + 11)], fill=BLUE_LIGHT)
        draw.line((x - 6, y, x + 6, y), fill=GOLD)
        draw.point((x - 6, y), fill=GOLD_LIGHT)
        charge_y = y + 8
    else:
        draw.polygon([(x, y), (x + 5, y + 3), (x + 4, y + 8),
                      (x, y + 12), (x - 4, y + 8), (x - 5, y + 3)],
                     fill=BLUE, outline=INK)
        draw.polygon([(x, y + 1), (x, y + 10), (x - 3, y + 7),
                      (x - 4, y + 4)], fill=BLUE_LIGHT)
        charge_y = y + 5
    draw.line((x, charge_y - 2, x, charge_y + 2), fill=GOLD)
    draw.line((x - 2, charge_y, x + 2, charge_y), fill=GOLD)
    draw.point((x, charge_y - 1), fill=GOLD_LIGHT)


def flag(draw, x, y):
    rect(draw, x - 1, y + 1, x + 1, y + 12, INK)
    draw.line((x, y + 2, x, y + 11), fill=WOOD_LIGHT)
    draw.polygon([(x + 1, y + 2), (x + 6, y + 2), (x + 10, y + 4),
                  (x + 18, y + 4), (x + 14, y + 7), (x + 17, y + 10),
                  (x + 10, y + 10), (x + 5, y + 8), (x + 1, y + 8)],
                 fill=BLUE, outline=INK)
    draw.line([(x + 2, y + 3), (x + 6, y + 3), (x + 10, y + 5),
               (x + 15, y + 5)], fill=BLUE_LIGHT)
    draw.line((x + 2, y + 4, x + 6, y + 4), fill=BLUE_LIGHT)
    draw.line((x + 2, y + 3, x + 2, y + 5), fill=GOLD)
    draw.point((x, y), fill=GOLD_LIGHT)
    draw.point((x, y + 1), fill=GOLD)


def cone(draw, x, tip, eave, half, *, pennant=False):
    height = eave - tip
    for y in range(tip, eave):
        depth = y - tip
        spread = max(0, (half - 2) * depth // height + 2 * (depth // max(1, height - 4)))
        xl, xr = x - spread, x + spread
        draw.line((xl, y, xr, y), fill=INK)
        if spread < 2:
            continue
        rect(draw, xl + 1, y, x + spread // 3, y, SHADOW)
        rect(draw, xl + 1, y, xl + max(1, spread // 3), y, DARK)
        if depth % 5 == 2:
            rect(draw, xl + 2, y, x + spread // 3, y, DARK)
            draw.point((max(xl + 1, x - spread // 2), y + 1), fill=STONE)
    draw.polygon([(x - half, eave - 1), (x + half, eave - 1),
                  (x + half, eave + 1), (x + half - 3, eave + 3),
                  (x - half + 3, eave + 3), (x - half, eave + 1)],
                 fill=SHADOW, outline=INK)
    draw.line((x - half + 1, eave, x + half - 1, eave), fill=DARK)
    draw.line((x - half + 1, eave, x - 1, eave), fill=STONE)
    if pennant:
        flag(draw, x, tip - 12)
    else:
        draw.point((x, tip - 2), fill=GOLD_LIGHT)
        draw.point((x, tip - 1), fill=GOLD)


def tower(draw, x, tip, eave, bottom, width, *, pennant=False, shield=False):
    left, right = x - width // 2, x + width // 2
    masonry(draw, left, eave, right, bottom, side=max(3, width // 4), phase=x)
    rect(draw, left, eave + 4, right, eave + 6, INK)
    draw.line((left + 1, eave + 4, right - 2, eave + 4), fill=LIGHT)
    draw.line((left + 1, eave + 5, right - 1, eave + 5), fill=DARK)
    window(draw, x - 3, eave + 9)
    if shield:
        textile(draw, x - 1, bottom - 16)
    cone(draw, x, tip, eave, width // 2 + 3, pennant=pennant)


def arch(draw, x, sill, width, height):
    half = width // 2
    left, right, top = x - half, x + half, sill - height
    outer = [(left - 2, sill), (left - 2, top + 7), (left + 1, top + 3),
             (x - 2, top), (x + 2, top), (right - 1, top + 3),
             (right + 2, top + 7), (right + 2, sill)]
    draw.polygon(outer, fill=DARK, outline=INK)
    draw.line([(left - 1, sill - 1), (left - 1, top + 7), (left + 2, top + 3),
               (x - 2, top + 1), (x + 2, top + 1)], fill=LIGHT)
    draw.polygon([(left, sill - 1), (left, top + 8), (left + 3, top + 4),
                  (x - 1, top + 3), (x + 1, top + 3), (right - 3, top + 4),
                  (right, top + 8), (right, sill - 1)], fill=WOOD_DARK, outline=INK)
    for dx in range(-half + 1, half, 3):
        start = top + 5 + max(0, abs(dx) - 2)
        draw.line((x + dx, start, x + dx, sill - 2), fill=WOOD)
    draw.line((x, top + 4, x, sill - 1), fill=INK)
    draw.line((left + 2, sill - 6, x - 1, sill - 6), fill=WOOD_DARK)
    draw.line((x + 1, sill - 6, right - 2, sill - 6), fill=WOOD_DARK)
    draw.point((x - 2, sill - 5), fill=GOLD)
    draw.point((x + 2, sill - 5), fill=GOLD)
    draw.line((left - 2, sill, right + 2, sill), fill=LIGHT)


def stair(draw, x, top, steps, *, width):
    for index in range(steps):
        y = top + index * 3
        half = width // 2 + index // 3
        rect(draw, x - half, y, x + half, y + 3, INK)
        draw.line((x - half + 1, y, x + half - 1, y), fill=LIGHT)
        draw.line((x - half + 1, y + 1, x + half - 1, y + 1), fill=STONE)
        draw.line((x - half + 2, y + 2, x + half - 1, y + 2), fill=DARK)


def plinth(draw, left, right, top, tiers, *, setback=5):
    for index in reversed(range(tiers)):
        x0, x1, y = left - index * setback, right + index * setback, top + index * 7
        masonry(draw, x0, y, x1, y + 8, side=7, course=5, phase=index * 3)
        draw.line((x0 + 1, y + 1, x1 - 2, y + 1), fill=LIGHT)
        draw.line((x0 + 2, y + 6, x1 - 2, y + 6), fill=SHADOW)


def draw_gatehouse(draw):
    plinth(draw, 18, 94, 111, 2, setback=4)
    masonry(draw, 23, 85, 88, 113, side=8)
    tower(draw, 55, 36, 68, 105, 36, pennant=True)
    tower(draw, 27, 57, 81, 112, 19, shield=True)
    tower(draw, 83, 52, 79, 112, 19, shield=True)
    masonry(draw, 35, 92, 75, 115, side=6, phase=4)
    draw.polygon([(32, 93), (42, 85), (68, 85), (78, 93), (78, 95), (32, 95)],
                 fill=SHADOW, outline=INK)
    draw.line([(34, 92), (43, 86), (66, 86)], fill=DARK)
    draw.line((33, 94, 74, 94), fill=STONE)
    textile(draw, 63, 69, banner=True)
    arch(draw, 54, 114, 15, 16)
    stair(draw, 54, 115, 4, width=22)



def main():
    blue = Image.new("RGBA", SIZE)
    draw_gatehouse(ImageDraw.Draw(blue))
    for team, colours in (("blue", {}), ("red", RED_TEAM), ("neutral", NEUTRAL)):
        sprite = Image.new("RGBA", SIZE)
        sprite.putdata([colours.get(pixel, pixel) for pixel in blue.getdata()])
        sprite.save(OUT / f"castle_a_{team}.png")


if __name__ == "__main__":
    main()
