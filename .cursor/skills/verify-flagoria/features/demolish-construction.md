# Demolish construction

Drive: drives/demolish_construction.gd
Also driven by: drives/two_player/demolish_client.gd and drives/two_player/demolish_host.gd
Source: Scripts/mechanics/building/construction_remover.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_tool_row.gd
Source: Scripts/mechanics/building/build_preview.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/interact/interaction.gd
Source: Scripts/ui/hud_tool_row.gd
Source: Scripts/ui/radial_menu.gd

Demolish (#701) removes one reachable plank or free-form wall cell, or the
whole footprint of an owned named construction. The refund is 50% of each
resource's cost, rounded down independently. Starting castles and constructions
held by another peer, mobs, or nobody are protected.

## How to get to it (user POV)

1. Stand near a construction and open Buildings. Tap the compact Demolish
   button to the right of the radial once. The X icon sits beside the label.
   The radial closes and a bottom-center hint with Cancel appears,
   including when you start from Sword.
2. Press the base of a reachable construction you own. The footprint is
   highlighted in red. The bottom strip shows the icon-first refund or the
   reason the construction cannot be removed.
3. Lift to remove the highlighted construction and collect the refund. Drag
   away before lifting to abort the press. The tool stays armed for another
   target. Tap Cancel to disarm.

## Driving it with verify-flagoria helpers

- **Drive (live).** `bin/launch.sh drives/demolish_construction.gd --display`.
  The drive uses the in-game wood grant, walks out of the starting castle, and
  places a tower using the Buildings picker. It returns to Sword, arms Demolish
  with one tap, checks Cancel and drag-to-abort, then removes the tower with a
  touch and verifies the five-wood refund. The drive checks that the hint, Cancel and refund strip stay at the bottom
  edge and clear of the target.
- **Proof.** `demolish-control` shows the compact button beside the open
  Buildings radial. `demolish-armed` shows the hint and Cancel, `demolish-targeted`
  shows the highlighted footprint and the refund icon with +12, and `demolish-gone` shows
  the cleared footprint and updated wood counter.
- **Unit.** `test_compact_demolish_control` checks the smaller touch area and
  one-tap arming. `test_construction_remove` covers ownership, protected castles,
  refunds, restored ground, and save changes for surviving cells.
- **Client drive.** Set `FLAGORIA_DEMOLISH_PORT` to the same unused UDP port in
  both terminals. Launch `drives/two_player/demolish_host.gd`, wait for
  `VERIFY_READY`, then launch `drives/two_player/demolish_client.gd --display`.
  The client plays the same input sequence and captures the armed, targeted,
  and cleared states.
  The host waits for the client's tower to appear and checks that every cell
  of its footprint clears after the client lifts.
- **Two peers.** `test_tower_place_two_players` sends a client demolition
  request while the builder is out of range and verifies that the tower and
  balances survive. It then checks removal of a free-form wall cell, a guard
  post, and the builder's tower. It measures footprint and map collision on
  both live peers, verifies each wood and stone refund goes to the builder,
  checks the host's own balance stays unchanged, and verifies that a third
  peer joins with all three targets absent. A separate tower owned by the
  host survives the client's in-range request.
- **Construction state.** `ConstructionPlacer._purchase` writes completed
  structures or wall cells immediately. `BuildWallPlacement` keeps the
  starter and extension previews local until the placement request succeeds.
  There is no replicated in-progress construction to demolish.
