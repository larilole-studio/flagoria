# Build barracks

Drive: drives/build_barracks.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/construction_placer.gd
Source: Scripts/mechanics/structures/structure_placer.gd

Interact-mode Barracks tool places `structures/barracks.txt` for 42 wood and 24 stone (#556).
The preview greens the full rotated footprint and charges 42 wood and 24 stone when `commit`
will place. On release, placement goes through `ConstructionPlacer`
(`BuildCosts.BARRACKS` → `StructurePlacer`). The builder owns the barracks. It
is not a flag tower: `StructurePlacer.towers()` does not list it. Land only; no
overlap with structures, players or water. Rotation follows #493. In multiplayer
the host validates and syncs through `StructureRequests`, including late joiners
and world saves. The barracks reserves all 20 cells and preserves the terrain beneath
them (#1078). Soldier training is #553.

## Sub-features

- `build-barracks-picker` Barracks button appears in the build picker with
  Plank, Tower, Castle, Guard and Wall, stays visible while multiplayer is on,
  and switches `BuildPlacement.tool` to Barracks.
- `build-barracks-place` release spends 42 wood and 24 stone and writes `barracks` owned by
  the local peer; water, overlap, and resource shortages leave balances intact.
- `build-barracks-sync` a client request syncs owner, anchor and rotation to the
  host, connected peers and a late joiner.
- `build-barracks-save` a placed barracks with rotation survives save and reload.

## How to get to it (user POV)

1. Host alone or two-player with at least 42 wood and 24 stone.
2. Open Buildings, tap Barracks, rotate if needed, then drag the centered preview to clear land (anchor
   on the gate cell).
3. Lift to place.

## Driving it with verify-flagoria helpers

Time cost: unit tests about 2 s together;
`test_barracks_save_round_trip` about 0.5 s; `test_barracks_build_two_players`
about 8–12 s per stress run. Drive about 25–45 s under xvfb.

- **Run (headless).** `godot --headless --path . --script res://tests/run_tests.gd -- --only=barracks_keeps_native_ground,building_seam_placement,barracks_not_a_tower,build_picker_buttons,barracks_save_round_trip,barracks_build_two_players`.
- **Proof.** `PASS test_building_seam_placement`, `PASS test_barracks_not_a_tower`, `PASS test_build_picker_buttons`, `PASS test_barracks_save_round_trip`, and `PASS test_barracks_build_two_players` with no `FAIL` after them.
- **Blueprint regression.** `PASS test_barracks_keeps_native_ground` covers the 5×4 footprint, gate anchor, four hero exits, and absence of ground paint.
- **Drive (live).** `bin/launch.sh drives/build_barracks.gd --seed 11 --display`.
  `barracks-preview` shows the placeable footprint and the wood and stone icons
  with 42 and 24.
  Compare `barracks-grass-before`, `barracks-placed`, and `barracks-loaded`. The
  same grass should reach the walls after placement and reload. The drive checks
  the drawn terrain, occupied cells, and owner entry behavior in both states.

## Gotchas

- The placement anchor is the gate at `(2,3)` of the 5×4 footprint, not the
  centre. Reach is checked on the anchor only.
- Barracks has no team flag, so capture and cities do not treat it as a tower.
