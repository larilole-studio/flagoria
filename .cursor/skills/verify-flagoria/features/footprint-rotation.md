# Footprint rotation

Drive: drives/footprint_rotation.gd
Source: Scripts/mechanics/building/footprint_orientation.gd
Source: Scripts/mechanics/building/build_placement_rotate.gd

When placing a tower, guard post or barracks, the bottom edge shows
the Rotate disc. Each tap turns the footprint 90° clockwise through turns 0–3 and
wraps back to 0. The footprint cells and placement refusals follow the turn.

New castles (including starting castles), mines and sawmills always use turn 0.
Their previews show the upright art and hide Rotate. The host clamps client
requests for these buildings to turn 0 before validation, placement and
publication to peers (#1053).

Existing saves and join sync preserve recorded turns for every building. A
legacy turned castle, mine or sawmill keeps its original footprint and entrances.
Changing that footprint could overlap other construction or extend off land.

## How to get to it

1. Enter interact mode and open Buildings.
2. Pick Castle, Mine or Sawmill to see an upright preview.
3. Pick Barracks and tap the bottom Rotate disc to turn its preview.
4. Drag from open playfield and lift to place at the previewed cell.

## Verification

The display drive checks the screen-edge targeting controls and captures `castle`, `mine`,
`sawmill`, `barracks-0` and `barracks-1`. The barracks footprint changes after
one tap. Rotate stays at the bottom edge, and the cost strip moves to the top
edge if its bottom position would cover the target.

The headless tests in `tools/verify.sh` cover:

- `test_structure_rotation_allowed_turns` for the allowed turns by kind.
- `test_structure_rotation_peer_request` for a client requesting turn 1 and the
  host and client agreeing on the placed turn for mine, sawmill, guard post and
  barracks. `test_castle_build_two_players` checks the same turn clamp for castles
  after the buyer meets the progression requirements.
- `test_structure_rotation_legacy_save_and_join` for the saved and synchronized
  turns of all three locked kinds.
- `test_structure_rotation_four_turns`, `test_structure_rotation_blocked` and
  `test_structure_rotation_save_roundtrip` for guard post geometry and persistence.

Changing the tool or leaving interact mode resets the preview to turn 0.
Plank and wall placement continue to follow the drag direction.
