# Build castle

Drive: drives/build_castle.gd
Also driven by: drives/castle_native_ground.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/castle_progression.gd
Source: Scripts/mechanics/building/construction_placer.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/structures/structure_placer.gd

An extra castle costs 95 wood and 70 stone at default tuning (#1104).
The builder needs a living owned wooden tower at level 2 or higher within
12 cardinal land steps of their assigned starter castle, plus five living
owned soldier members. The original castle site remains the home anchor
after a capture. Players without an assigned castle use the spawn cell.
Water and bridges interrupt the land route. Formations contribute their
surviving members and training jobs count once the recruits spawn.

## How to get to it

1. Upgrade a wooden tower near home and recruit five soldiers at a barracks.
2. Open Buildings, choose Castle, and drag the centered preview to clear land.
3. Check the screen-edge strip for the price or missing requirements.
4. Release on a legal footprint to place the upright castle with your team flag.

## Proof

- **Construction seam.** `test_building_seam_placement` checks the lock
  with no tower and with five pending jobs, then places with a live squad.
- **Two-peer scenario.** `test_castle_build_two_players` checks the host's
  explicit refusal and the buyer's unchanged balance. After replication of
  a qualifying tower and squad, the buyer pays 95 wood and 70 stone and both
  peers and a late joiner agree on the placed castle.
- **Drive.** `bin/launch.sh drives/build_castle.gd --display` uses seed 11.
  `castle-locked` shows both requirements on the screen edge, and
  `castle-needs-soldiers` shows the remaining requirement after staging a
  qualifying tower. `castle-ready` shows a green footprint and price icons.
  `extra-castle-placed` shows the castle after the placement debit.
- **Terrain, score, and saves.** `test_castle_keeps_native_ground` checks the castle definition. `drives/castle_native_ground.gd` compares
  native grass, dark ground and shoreline before and after placement.
  `test_build_castle_land_score_flag` checks land scoring and
  `test_build_castle_save_round_trip` checks saves, including legacy rotation.

The free starting castle uses its own grant path. Player purchases use the
same prerequisites in the preview and the authoritative construction transaction.
