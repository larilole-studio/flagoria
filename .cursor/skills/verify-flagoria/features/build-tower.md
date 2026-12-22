# Build tower

Drive: drives/build_tower.gd
Source: Scripts/mechanics/building/build_preview.gd
Source: Scripts/mechanics/building/build_placement.gd

The [front-facing](../../../../docs/art/perspective.md) tower costs 24 wood (#273, #827). Tower sits in the inner Buildings ring and uses a pointed-roof pictogram. The tool previews the 3×3 `tower_wood` footprint and a translucent tower at
the snapped screen center: all green and "24 wood" when `commit` will place, all red with a
refusal reason otherwise. On release, placement goes through
`ConstructionPlacer` (`BuildCosts.TOWER` → `StructurePlacer` writing
`structures/tower_wood.txt`). The tower reserves all nine cells and preserves
the terrain underneath through placement and reload (#1079). The builder owns
the tower and its team flag so
`TowerCapture` can take it (#274). Land only; no overlap with structures,
players or mobs; unlimited count. The Tower icon stays visible in multiplayer;
a client asks the host ([Conquest sync](./conquest-sync.md), #497). The solved
`TOWER_STONE_*` ring supplies collision beneath the sprite and the center cell
supplies the team flag. The tower stays upright for all four footprint
rotations. The facing arrow follows the anchor and the banner takes the
owner's color.

## Sub-features

- `tower-range-preview` a dithered stone ring with survey ticks follows the flag during placement. Cancelling or placing clears the preview. Selecting an owned flag shows the same firing range beside the solid gold land-coverage ring. The firing ring uses the host setting, including on clients and late joiners.

- `build-tower-picker` Tower appears in the Buildings picker,
  stays visible while multiplayer is on (#497), and switches `BuildPlacement.tool` to Tower.
- `build-tower-preview` footprint cells and cost match what commit places and
  charges; red when refused (wrong ground, occupied, short wood).
  A clear anchor beyond reach reports `out of reach`, not `occupied` (#386).
- `build-tower-cache` the placer lazily reads/parses `tower_wood.txt` once and
  reuses its read-only `Structure` for footprint, checks and placement across
  cell changes (#386). No per-cell file read, parse or name-regex compile;
  a new placer reads the file again. Other named structures are unchanged.
- `build-tower-place` release spends 24 wood and writes `tower_wood` owned by
  the local peer; ConstructionPlacer refuses water and overlaps. A client requests placement from the host.

## How to get to it (user POV)

1. Start a local game (Host alone or offline) with at least 24 wood.
2. Open Buildings to show the picker.
3. Tap Tower, then drag from open playfield to move the preview to clear land; the 3×3 footprint greens with "24 wood".
   Lift to place. The tower's banner takes the builder's colour.

## Driving it with verify-flagoria helpers

Placement and charge use the shared
[construction seam](./construction-placement.md).
`test_build_tower_preview_matches_commit` about 0.5 s (~2.2 s alone);
`test_build_tower_drag_places_and_demolish_taps` about 0.5 s (~2.2 s alone).
`test_build_tower_out_of_reach` about 0.12 s (~2.6 s alone with `--only=`);
`test_construction_tower_footprint_stable` about 0.06 s (~2.6 s alone).
Staged screenshot harness about 3 s under xvfb.

- **Run (headless).** `godot --headless --path . --script res://tests/run_tests.gd -- --only=building_seam_placement,building_seam_refund,build_picker_buttons,build_tower_preview_matches_commit,build_tower_tap_places,build_tower_out_of_reach,construction_tower_footprint_stable`.
- **Range proof.** `test_tower_range_preview` checks both build tools, cancellation and owned selection. The `test_tower_gun_two_players` fixture sets the host range to 88 px and both clients’ local settings to 48 px, then checks every preview uses 88 px.
- **Proof.** Headers `-- test_building_seam_placement`,
  `-- test_building_seam_refund`,
  `-- test_build_picker_buttons`,
  `-- test_build_tower_preview_matches_commit`,
  `-- test_build_tower_drag_places_and_demolish_taps`, `-- test_build_tower_out_of_reach` and
  `-- test_construction_tower_footprint_stable` in `artifacts/verify.log` with no `FAIL`
  after them. The reach test also checks no wood is spent / no tower is placed
  on refusal, then moving into reach restores the green preview. The cache
  test checks identity across anchors and that placement leaves the definition
  unchanged.
- **Blueprint regression.** Run `godot --headless --path . --script res://tests/run_tests.gd -- --only=tower_keeps_native_ground`.
  `PASS test_tower_keeps_native_ground` covers the 3×3 footprint, south anchor,
  and absence of ground paint.
- **Drive (live).** Run `bin/launch.sh drives/build_tower.gd --display`.
  Compare `tower-grass-before.png`, `tower-placed.png`, and `tower-loaded.png`.
  The same grass should reach the tower walls after placement and reload.
  The drive checks the drawn terrain, occupied cells, and owner exits in both states.
- **Resource preview.** Run `bin/launch.sh drives/admin_grant_resources.gd --display`.
  `tower-preview-refused.png` shows the tower over the red plot and the wood
  refusal. After granting wood from the Menu, `tower-preview.png` shows the
  tower over a green plot with the cost and a dithered stone range ring. `tower-placed.png` shows the solid
  blue tower and the remaining wood.
- **Visual (staged).** Run
  `bin/drive-build-tower-screenshot.sh`: it sets up clear land and 24 wood,
  captures `docs/screenshots/build_tower_preview.png` (green footprint,
  "24 wood"), then moves the player beyond reach and captures
  `docs/screenshots/build_tower_out_of_reach.png` (red footprint,
  "out of reach").

## Gotchas

- Placement must go through `ConstructionPlacer`; do not call
  `place_structure` from the UI layer.
- Preview green cells and cost must match what `commit` places; a short-wood
  or occupied footprint is all red with cost 0.
- Peer sync of a placed tower goes through `StructureRequests` (#497). Do not
  write the tower on the client.

Owned towers can also receive a [tower upgrade](./defense-upgrades.md).
