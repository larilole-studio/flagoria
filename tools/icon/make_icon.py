#!/usr/bin/env python3
"""Render and verify the Flagoria app and Android launcher icons."""

import argparse
import math
from pathlib import Path

from PIL import Image, ImageDraw

ART = Path(__file__).resolve().parents[2] / "art" / "icon"
GRID = ART / "crest_128.txt"
GRID_SIZE = 128
BACKGROUND = (27, 47, 48, 255)
PALETTE = {
    "O": (20, 27, 27),  # outline and shadow
    "T": (36, 59, 59),  # inner teal panel
    "B": (129, 96, 71),  # outer bevel shadow
    "r": (143, 62, 86),  # flag shadow
    "b": (180, 140, 80),  # inner bevel shadow
    "G": (212, 166, 84),  # gold trim and pole
    "R": (224, 57, 76),  # flag
    "g": (232, 189, 112),  # inner bevel highlight
    "H": (244, 91, 89),  # flag highlight
    "Y": (255, 225, 141),  # outer bevel and pole highlight
}

# Android layer, visible viewport and safe circle are 108dp, 72dp and 66dp.
ADAPTIVE = 432
SAFE_RADIUS = 132


def load_grid():
    rows = GRID.read_text(encoding="utf-8").splitlines()
    if len(rows) != GRID_SIZE or any(len(row) != GRID_SIZE for row in rows):
        raise SystemExit(f"{GRID.name} must be {GRID_SIZE} rows of {GRID_SIZE} characters")
    art = Image.new("RGBA", (GRID_SIZE, GRID_SIZE))
    for y, row in enumerate(rows):
        for x, symbol in enumerate(row):
            if symbol != ".":
                art.putpixel((x, y), PALETTE[symbol] + (255,))
    return art


def up(img, scale):
    return img.resize((img.width * scale, img.height * scale), Image.Resampling.NEAREST)


def fits_safe_zone(art, scale, ox, oy):
    """True if every opaque art pixel lies inside the adaptive safe circle."""
    c = ADAPTIVE / 2
    for y in range(art.height):
        for x in range(art.width):
            if art.getpixel((x, y))[3] == 0:
                continue
            for px, py in ((x, y), (x + 1, y), (x, y + 1), (x + 1, y + 1)):
                if math.hypot(ox + px * scale - c, oy + py * scale - c) > SAFE_RADIUS:
                    return False
    return True


def foreground(art):
    for scale in range(SAFE_RADIUS * 2 // GRID_SIZE, 0, -1):
        offset = (ADAPTIVE - GRID_SIZE * scale) // 2
        if fits_safe_zone(art, scale, offset, offset):
            fg = Image.new("RGBA", (ADAPTIVE, ADAPTIVE))
            fg.paste(up(art, scale), (offset, offset))
            return fg
    raise SystemExit("crest does not fit the adaptive safe zone")


def full_icon(art, size):
    img = Image.new("RGBA", art.size, BACKGROUND)
    img.alpha_composite(art)
    return img.resize((size, size), Image.Resampling.NEAREST)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="compare generated and committed pixels")
    parser.add_argument("--preview", type=Path, help="write launcher previews to this folder")
    args = parser.parse_args()
    art = load_grid()
    fg = foreground(art)
    bg = Image.new("RGBA", fg.size, BACKGROUND)
    outputs = {
        "icon.png": full_icon(art, 256),
        "launcher_main_192.png": full_icon(art, 192),
        "launcher_fg_432.png": fg,
        "launcher_bg_432.png": bg,
    }
    for name, generated in outputs.items():
        path = ART / name
        if not args.check:
            generated.save(path)
            continue
        with Image.open(path) as committed:
            if committed.size != generated.size or committed.convert("RGBA").tobytes() != generated.tobytes():
                raise SystemExit(f"{name} differs from generated pixels; run tools/icon/make_icon.py")
    if args.check:
        print("PASS app icon and launcher icons regenerate identically")
    if args.preview:
        preview(args.preview, art, fg, bg)


def adaptive_masked(fg, bg, size, *, circle=True):
    """Composite the visible 72dp viewport with an optional circular mask."""
    comp = bg.copy()
    comp.alpha_composite(fg)
    inset = ADAPTIVE * 18 // 108
    comp = comp.crop((inset, inset, ADAPTIVE - inset, ADAPTIVE - inset))
    comp = comp.resize((size, size), Image.Resampling.NEAREST)
    if circle:
        mask = Image.new("L", (size * 4, size * 4))
        ImageDraw.Draw(mask).ellipse((0, 0, size * 4 - 1, size * 4 - 1), fill=255)
        comp.putalpha(mask.resize((size, size), Image.Resampling.LANCZOS))
    return comp


def preview(out, art, fg, bg):
    out.mkdir(parents=True, exist_ok=True)
    full_icon(art, 512).save(out / "icon_512.png")
    adaptive_masked(fg, bg, 512).save(out / "icon_adaptive_512.png")
    small = Image.new("RGBA", (120, 64))
    small.alpha_composite(adaptive_masked(fg, bg, 48, circle=False), (8, 8))
    small.alpha_composite(adaptive_masked(fg, bg, 48), (64, 8))
    small.save(out / "launcher_masks_48.png")
    # Safe-zone overlay for review.
    ov = bg.copy()
    ov.alpha_composite(fg)
    d = ImageDraw.Draw(ov)
    c = ADAPTIVE / 2
    d.ellipse([c - SAFE_RADIUS, c - SAFE_RADIUS, c + SAFE_RADIUS, c + SAFE_RADIUS],
              outline=(255, 0, 255, 255), width=2)
    ov.save(out / "adaptive_safe_zone.png")
    # Phone home-screen mock with the icon at 48 px among placeholder icons.
    w, h = 360, 640
    phone = Image.new("RGBA", (w, h))
    pd = ImageDraw.Draw(phone)
    for y in range(h):
        t = y / h
        pd.line([(0, y), (w, y)], fill=(int(40 + 30 * t), int(30 + 20 * t), int(70 + 40 * t), 255))
    pd.rectangle([0, 0, w, 24], fill=(24, 18, 44, 255))
    pd.text((12, 6), "12:00", fill=(255, 255, 255, 255))
    icon48 = adaptive_masked(fg, bg, 48)
    cols, cell = 4, 80
    x0, y0 = (w - cols * cell) // 2, 380
    others = [(0xD1, 0x4B, 0x34), (0x4A, 0x52, 0x70), (0xA8, 0xA1, 0x29), (0x2D, 0x69, 0x7B),
              (0x8F, 0x3E, 0x56), (0x56, 0x86, 0x4C), (0xE4, 0x6D, 0x3A)]
    names = ["Clock", "Mail", "Notes", "Maps", "Music", "Files", "Camera"]
    k = 0
    for i in range(8):
        cx = x0 + (i % cols) * cell + (cell - 48) // 2
        cy = y0 + (i // cols) * 96
        if i == 5:
            phone.alpha_composite(icon48, (cx, cy))
            label = "Flagoria"
        else:
            pd.ellipse([cx, cy, cx + 47, cy + 47], fill=others[k] + (255,))
            label = names[k]
            k += 1
        tw = pd.textlength(label)
        pd.text((cx + 24 - tw / 2, cy + 54), label, fill=(255, 255, 255, 255))
    pd.rounded_rectangle([20, h - 40, w - 20, h - 12], radius=14, fill=(92, 80, 128, 255))
    phone.save(out / "phone_mock_48.png")
    up(phone, 2).save(out / "phone_mock_48_x2.png")
    print("previews written to", out)


if __name__ == "__main__":
    main()
