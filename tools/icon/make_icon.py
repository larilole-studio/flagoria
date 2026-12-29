#!/usr/bin/env python3
"""Render and verify the Flagoria app and Android launcher icons."""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw

ART = Path(__file__).resolve().parents[2] / "art" / "icon"
SOURCE = ART / "sky_archipelago.png"
BACKGROUND = (47, 145, 224, 255)

# Android layer, visible viewport and safe circle are 108dp, 72dp and 66dp.
ADAPTIVE = 432
ART_SIZE = 264


def resize(art, size):
    return art.resize((size, size), Image.Resampling.BOX)


def foreground(art):
    """Center the scene and extend its sky into Android's motion margins."""
    tile = resize(art, ART_SIZE)
    inset = (ADAPTIVE - ART_SIZE) // 2

    # Extend edge pixels so the launcher can move the art without exposing seams.
    strip = Image.new("RGBA", (ADAPTIVE, ART_SIZE))
    strip.paste(tile, (inset, 0))
    strip.paste(tile.crop((0, 0, 1, ART_SIZE)).resize((inset, ART_SIZE)), (0, 0))
    strip.paste(tile.crop((ART_SIZE - 1, 0, ART_SIZE, ART_SIZE)).resize((inset, ART_SIZE)),
                (inset + ART_SIZE, 0))
    layer = Image.new("RGBA", (ADAPTIVE, ADAPTIVE))
    layer.paste(strip, (0, inset))
    layer.paste(strip.crop((0, 0, ADAPTIVE, 1)).resize((ADAPTIVE, inset)), (0, 0))
    layer.paste(strip.crop((0, ART_SIZE - 1, ADAPTIVE, ART_SIZE)).resize((ADAPTIVE, inset)),
                (0, inset + ART_SIZE))
    return layer


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="compare generated and committed pixels")
    parser.add_argument("--preview", type=Path, help="write launcher previews to this folder")
    args = parser.parse_args()
    with Image.open(SOURCE) as source:
        art = source.convert("RGBA")
    fg = foreground(art)
    bg = Image.new("RGBA", fg.size, BACKGROUND)
    outputs = {
        "icon.png": resize(art, 256),
        "launcher_main_192.png": resize(art, 192),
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
    resize(art, 512).save(out / "icon_512.png")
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
    safe_radius = 132
    d.ellipse([c - safe_radius, c - safe_radius, c + safe_radius, c + safe_radius],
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
    phone.resize((w * 2, h * 2), Image.Resampling.NEAREST).save(out / "phone_mock_48_x2.png")
    print("previews written to", out)


if __name__ == "__main__":
    main()
