#!/usr/bin/env python3
"""Preview a registered ground anchor and optionally save its generated shadow."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import sys
import tempfile

from PIL import Image

import generate_shadows as shadows


def save(root, asset, row, expected, spec, anchors, sun, tiles, output):
    # The OS releases this lock when Studio or its helper exits.
    checkout_id = hashlib.sha256(str(root).encode()).hexdigest()
    lock_path = Path(tempfile.gettempdir()) / f"flagoria-shadow-{checkout_id}.lock"
    with lock_path.open("ab") as lock:
        if sys.platform == "win32":
            import msvcrt
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        anchor_path = root / shadows.ANCHORS
        previous = anchor_path.read_bytes()
        if hashlib.sha256(previous).hexdigest() != expected:
            raise ValueError("Anchors changed on disk. Reopen Studio before saving.")
        spec["row"] = row
        match = f'({re.escape(json.dumps(asset))}\\s*:\\s*{{[^{{}}]*?"row"\\s*:\\s*)\\d+'
        updated = re.sub(match, lambda token: token[1] + str(row), previous.decode(), count=1)
        if json.loads(updated) != anchors:
            raise ValueError("Could not update the selected anchor.")
        image = next(image for name, image in shadows.outputs(root, anchors, sun, tiles) if name == output)
        output_path = root / output
        old_image = output_path.read_bytes() if output_path.exists() else None
        shadows.write_atomic(output_path, shadows.png_bytes(image))
        try:
            shadows.write_atomic(anchor_path, updated.encode())
        except OSError:
            if old_image is None:
                output_path.unlink()
            else:
                shadows.write_atomic(output_path, old_image)
            raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("asset")
    parser.add_argument("row", type=int)
    parser.add_argument("preview", type=Path)
    parser.add_argument("--save", metavar="ANCHOR_SHA256")
    args = parser.parse_args()
    root = shadows.ROOT
    try:
        anchors = json.loads((root / shadows.ANCHORS).read_bytes())
        sun = json.loads((root / shadows.SUN).read_bytes())
        tiles = shadows.tile_coordinates(root)
        if spec := anchors["sprites"].get(args.asset):
            source = shadows.sprite_source(root, Path(args.asset), spec)
            output = shadows.sibling(Path(args.asset))
        elif spec := anchors["tiles"].get(args.asset):
            with Image.open(root / shadows.TILE_ATLAS) as atlas:
                source = shadows.tile_source(atlas, tiles[args.asset], spec)
            output = shadows.sibling(shadows.TILE_ATLAS)
        else:
            raise ValueError("Choose a registered shadow caster.")
        projected = shadows.project(source, args.row, sun)
        source.save(args.preview / "sprite.png", compress_level=1)
        projected.save(args.preview / "shadow.png", compress_level=1)
        if args.save:
            save(root, args.asset, args.row, args.save, spec, anchors, sun, tiles, output)
    except (OSError, ValueError, KeyError) as error:
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
