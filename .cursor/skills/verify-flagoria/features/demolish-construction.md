# Demolish construction

Drive: drives/demolish_construction.gd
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

1. Stand near a construction and open Buildings. Tap the separate Demolish
   control on the right once. The radial closes and the armed hint and Cancel
   button appear at the bottom, including when you start from Sword.
2. Press the base of a reachable construction you own. The footprint is
   highlighted in red and shows the refund, or the reason it cannot be removed.
3. Lift to remove the highlighted construction and collect the refund. Drag
   away before lifting to abort the press. The tool stays armed for another
   target. Tap Cancel to disarm.

## Driving it with verify-flagoria helpers

- **Drive (live).** `bin/launch.sh drives/demolish_construction.gd --display`.
  The drive uses the in-game wood grant, walks out of the starting castle, and
  places a tower using the Buildings picker. It returns to Sword, arms Demolish
  with one tap, checks Cancel and drag-to-abort, then removes the tower with a
  touch and verifies the five-wood refund.
- **Proof.** `demolish-armed` shows the hint and Cancel, `demolish-targeted`
  shows the highlighted footprint and `+5 wood`, and `demolish-gone` shows
  the cleared footprint and updated wood counter.
- **Unit.** `test_construction_remove` covers ownership, protected castles,
  refunds, restored ground, and save changes for surviving cells.
- **Two peers.** `test_tower_place_two_players` covers the host refusing a
  foreign tower, applying the builder's own removal, and syncing a late joiner.
