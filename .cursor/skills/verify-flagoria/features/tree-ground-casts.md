# Tree ground casts (#948)

Drive: drives/tree_ground_cast.gd
Source: Scripts/mechanics/trees/tree_casts.gd
Source: Scripts/mechanics/structures/ground_cast.gd
Source: Scripts/mechanics/trees/tree_cuts.gd
Source: Scripts/world/TileMap.gd

Live tree trunks cast southeast in the same ground ink as bastions and
ballistas. Small pines and stumps have shorter casts. A multi-tile canopy
shares the cast at its trunk. The ground pass clips the result at the island
rim. Tree and stump footprint textures are reused across maps. A cut swaps the tree's cast for its stump's, and the same tile paint
paths restore the appropriate cast when a tree sprouts, regrows, or loads.
Tree cast lengths are 60% of the #943 values, rounded to the nearest integer (#1054).

The default-zoom fixture shows the tree variants and defenses on grass and
sand next to a mixed palisade and stone wall in `after-day`, `after-dusk`, `after-night` and `after-dawn` at the
same framing. Cast opacity eases to 0.25 at night, sampling the synced clock
every 0.25 seconds. The headless `test_ground_cast_opacity` covers the curve,
the cycle-off switch and unchanged opacity. Compare the tree at the sand edge's
cast with trees on uninterrupted ground. In `after-cut`, the bushy tree in the
left half of the first sand row leaves a short stump cast. In
`after-stump-removal`, a barracks covers that cell. The real chop input
and hit frames are covered by [Chop trees](./chop-trees.md). The existing
[cut sync](./cut-sync.md) and [tree sprout](./tree-sprouts.md) checks cover the
shared game state that drives each peer's visuals.

Also driven by: drives/two_player/tree_ground_cast.gd

Launch the paired fixture under a display twice with the same fresh
`TREE_CAST_PEER_EXCHANGE` directory and set `TREE_CAST_PEER_ROLE` to `host`
and `peer` respectively. Compare `night-host` and `night-joiner` for the
same night opacity after joining a match already at night. Both cameras
frame the same trees through a host
cut, stump removal, sprout, save reload and regrowth.

For the before shots and the profile, extract
`art/flagoria/flagoria_tiles_v4.png` from the base revision and pass its file
path as `TREE_CAST_BASE_ATLAS` to the same displayed drive. It captures day and
night with the baked art, then samples the fixed woodland camera for 30 seconds
per mode with VSync disabled, alternating 15-second samples to reduce drift.
The log reports wall-clock frame, render CPU and render GPU p95, plus cast
redraws in the sampling windows. The frame p95 budget is 0.5 ms of added
time with zero steady-state cast redraws.
