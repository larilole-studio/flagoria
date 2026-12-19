# Static sprite shadows

Edit shadowless art and register its contact row in
[data/shadows/anchors.json](../data/shadows/anchors.json). Rows are zero-based in
the source sprite, from the top of the selected crop for a sheet or multi-tile
asset. Set an entry to `null` to opt out or to mark a tile that belongs to a
multi-tile silhouette. Point a structure entry at its sprite or atlas tile.
An atlas tile entry can name a `source` PNG to check that the packed pixels
match the original sprite.

The generator projects the alpha silhouette onto the ground. The contact row
keeps its original coordinates and higher rows span the ground in the shared
sun direction. Edit [sun.json](../data/shadows/sun.json) to tune direction,
squash and opacity together.

Install the development dependencies with
`python3 -m pip install -r requirements-dev.txt`, then run
`python3 tools/art/generate_shadows.py`. Commit the spec, source edits,
generated sibling PNGs and any new Godot import sidecars. Keep the shadow PNG
origin aligned to the source sprite or crop origin. The tile atlas packs a
64×64 slot per source tile at the contact tile's atlas coordinates.

`python3 tools/art/generate_shadows.py --check` checks asset coverage,
generated PNG drift and ad-hoc gameplay shadow drawing. Keep shadow drawing
in the shared shadows module.
