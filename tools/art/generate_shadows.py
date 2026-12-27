#!/usr/bin/env python3
"""Regenerate ground shadows from the static sprite alpha and ground anchors."""

import argparse
import io
import json
from pathlib import Path
import re
import sys
import tempfile

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
ANCHORS = Path("data/shadows/anchors.json")
SUN = Path("data/shadows/sun.json")
TILE_ATLAS = Path("art/flagoria/flagoria_tiles_v4.png")
TILE_CATALOGS = (
    Path("Scripts/mechanics/walls/wall_progression.gd"),
    Path("Scripts/world/tile_catalog.gd"),
    Path("Scripts/world/rock_variants.gd"),
)
TILE_SIZE = 16
SLOT_SIZE = 64
STATIC_TILE = re.compile(
    r"^(?:TREE(?:_|$)|WALL_|PALISADE_|PROP_|BARRACKS_|ROCK_FLOAT_|"
    r"ARCHER_POST_PALISADE_|WATCHTOWER_|TOWER_WOOD_|STONE_|(?:BUSH|STUMP|BUSH_STUMP|FLOWER|STONES)$)"
)


def project(source, row, sun):
    """Project toward the ground from the source contact row in pixel space."""
    if type(row) is not int or not 0 <= row < source.height:
        raise ValueError(f"anchor row {row} is outside the sprite")
    dx, dy = [axis * scale for axis, scale in zip(sun["direction"], sun["squash"])]
    if not 0 <= dx <= 1 or not 0 < dy <= 1:
        raise ValueError("supported ground projection is east and south by at most one pixel per row")
    silhouette = source.convert("RGBA").getchannel("A")
    bounds = silhouette.getbbox()
    output = Image.new("RGBA", (source.width + round(row * dx), source.height + round(row * dy)))
    if bounds is None:
        return output
    values = silhouette.load()
    pixels = output.load()
    for y in range(bounds[1], min(bounds[3], row + 1)):
        height = row - y
        shift = round(height * dx)
        ground = row + round(height * dy)
        for x in range(bounds[0], bounds[2]):
            alpha = values[x, y]
            if alpha < 64:
                continue
            value = round(alpha * sun["opacity"])
            if value > pixels[x + shift, ground][3]:
                pixels[x + shift, ground] = (*sun["color"], value)
    return output


def sibling(path):
    return path.with_stem(path.stem + "_shadow")


def png_bytes(image):
    stream = io.BytesIO()
    image.save(stream, format="PNG", compress_level=9)
    return stream.getvalue()


def coverage(root, anchors, tiles):
    structures = {p.stem for p in (root / "structures").glob("*.txt")}
    sprites = {
        str(p.relative_to(root))
        for p in (root / "art/structures").glob("*.png")
        if not p.stem.endswith("_shadow")
    }
    for kind, expected in (
        ("structures", structures),
        ("sprites", sprites),
        ("tiles", {key for key in tiles if STATIC_TILE.match(key)}),
    ):
        declared = set(anchors[kind])
        if missing := sorted(expected - declared):
            raise ValueError(f"missing shadow specs for {kind}: {', '.join(missing)}")
        if stale := sorted(declared - expected):
            raise ValueError(f"unknown shadow specs for {kind}: {', '.join(stale)}")
    for kind, asset in anchors["structures"].items():
        if asset is not None and asset not in anchors["sprites"] and asset not in anchors["tiles"]:
            raise ValueError(f"unknown shadow asset for {kind}: {asset}")


def lint(root):
    ad_hoc = re.compile(
        r"(?:draw_\w+\s*\([^\n]*\b(?:shadow|cast_ink)\b|"
        r"\b\w*(?:shadow|ground_cast)\w*\s*(?::=|=)\s*(?:Sprite2D|Node2D|ColorRect)\.new\(|"
        r"\bdefine_shape\s*\()",
        re.IGNORECASE,
    )
    for path in (root / "Scripts").rglob("*.gd"):
        relative = path.relative_to(root).as_posix()
        if relative.startswith(
            ("Scripts/mechanics/shadows/", "Scripts/ui/", "Scripts/shell/")
        ):
            continue
        if match := ad_hoc.search(path.read_text()):
            raise ValueError(f"ad-hoc shadow in {relative}: {match[0]}")


def sprite_source(root, path, spec):
    with Image.open(root / path) as source:
        if crop := spec.get("crop"):
            x, y, width, height = crop
            return source.crop((x, y, x + width, y + height))
        return source.copy()


def tile_source(source, coordinates, spec):
    column, row = coordinates
    above = spec.get("tiles_above", 0)
    x, y = column * TILE_SIZE, (row - above) * TILE_SIZE
    width = spec.get("tiles_wide", 1) * TILE_SIZE
    return source.crop((x, y, x + width, (row + 1) * TILE_SIZE))


def tile_coordinates(root):
    return {
        key: (int(x), int(y))
        for catalog in TILE_CATALOGS
        for key, x, y in re.findall(
            r'^\s*(?:const |")([A-Z_0-9]+)(?: :=|":) Vector2i\((\d+), (\d+)\)',
            (root / catalog).read_text(),
            re.M,
        )
    }


def outputs(root, anchors, sun, tiles):
    for name, spec in anchors["sprites"].items():
        if spec is not None:
            path = Path(name)
            yield sibling(path), project(sprite_source(root, path, spec), spec["row"], sun)

    with Image.open(root / TILE_ATLAS) as source:
        atlas = Image.new("RGBA", tuple(side // TILE_SIZE * SLOT_SIZE for side in source.size))
        for key, spec in anchors["tiles"].items():
            if spec is None:
                continue
            coordinates = tiles[key]
            crop = tile_source(source, coordinates, spec)
            if sprite_path := spec.get("source"):
                crop = crop.convert("RGBA")
                with Image.open(root / sprite_path) as sprite:
                    if sprite.size != crop.size or sprite.convert("RGBA").tobytes() != crop.tobytes():
                        raise ValueError(f"{key} atlas pixels differ from {sprite_path}")
            texture = project(crop, spec["row"], sun)
            if max(texture.size) > SLOT_SIZE:
                raise ValueError(f"{key} shadow exceeds its {SLOT_SIZE}px atlas slot")
            column, row = coordinates
            atlas.paste(texture, (column * SLOT_SIZE, row * SLOT_SIZE))
        yield sibling(TILE_ATLAS), atlas


def write_atomic(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temp = Path(handle.name)
        try:
            handle.write(data)
            handle.close()
            temp.chmod(0o644)
            temp.replace(path)
        finally:
            temp.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if specs or generated files drift")
    args = parser.parse_args()
    anchors = json.loads((ROOT / ANCHORS).read_text())
    sun = json.loads((ROOT / SUN).read_text())
    tiles = tile_coordinates(ROOT)
    try:
        coverage(ROOT, anchors, tiles)
        if args.check:
            lint(ROOT)
            clock = ROOT / "Scripts/mechanics/day_night/day_night.gd"
            multiplier = re.search(r"^const SHADOW_NIGHT_OPACITY := ([\d.]+)$", clock.read_text(), re.M)
            if multiplier is None or float(multiplier[1]) != sun["night_multiplier"]:
                raise ValueError("the clock and sun config have different night shadow opacity")
        generated = {path: png_bytes(image) for path, image in outputs(ROOT, anchors, sun, tiles)}
        stale = set((ROOT / "art/structures").glob("*_shadow.png")) - {
            ROOT / path for path in generated
        }
        if stale:
            raise ValueError("remove unregistered shadows: " + ", ".join(sorted(p.name for p in stale)))
        for path, data in generated.items():
            dest = ROOT / path
            if dest.is_file() and dest.read_bytes() == data:
                continue
            if args.check:
                raise ValueError(f"{path} drifted; regenerate with python3 tools/art/generate_shadows.py")
            write_atomic(dest, data)
    except (OSError, ValueError, KeyError) as error:
        print(f"shadow assets: {error}", file=sys.stderr)
        return 1
    print(f"shadow assets: {len(generated)} outputs verified" if args.check else "shadow assets: generated")
    return 0


if __name__ == "__main__":
    sys.exit(main())
