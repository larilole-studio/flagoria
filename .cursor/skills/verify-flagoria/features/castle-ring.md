# Castle ring exits and gates

Drive: drives/castle_ring.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/player/player_input.gd
Source: Scripts/mechanics/npcs/soldier.gd

The ring drive selects Medium before hosting to use the seeded land around the starting castle.

Also driven by: drives/two_player/castle_ring_enemy.gd

A closed palisade around the starting castle still has a way out. The owner
taps one segment into a gate and walks through it. The castle's own west
approach stays clear of that ring, so the owner also leaves the building
there. An enemy soldier stops at the gate and spends one wall HP. The sea
on this shore closes the southwest corner the palisade does not cover.

A palisade touching the rear battlements draws a masonry attachment under its
collar. A stone ring against the right edge gets a transition across the join.
The starting gate and team-coloured ring keep their original art.

The drive builds both wall runs through the Wall tool on seed 11. One tree
on the east run is chopped first. Screens show the closed ring, the gate,
the hero outside it, the free building side, and the enemy still outside.

The nested drive stages the same ring, then repeats the gate tap, the west
exit, and the enemy check.

## How to get to it (user POV)

1. Host a world and stand by the starting castle.
2. Open Buildings, choose Wall, and lay a ring that meets the shore.
3. Tap one palisade to turn it into a gate. Walk out. Enemies stay outside.
4. Walk back through the castle's west side, which the ring does not block.

## Driving it with verify-flagoria helpers

Preconditions: `doctor.sh` exits `0`. Time cost: the live drive is about
45 s under xvfb. The nested enemy drive is about 30 s and is not selected
by the gameplay drive job. No new headless test.

- **Drive (live).** `bin/launch.sh drives/castle_ring.gd --display` (under xvfb).
  Steps `closed ring around the castle`, `tap the north palisade into a gate`,
  `walk out through the gate`, `walk back in and out through the castle's west side`,
  and `an enemy soldier tries the gate`.
- **Proof.** Snapshots `walled-in`, `gate`, `outside-gate`, `building-side`,
  and `enemy-blocked`. The nested script's snapshots are `building-side` and
  `enemy-blocked`.

## Gotchas

- The first palisade has to touch the castle. The ring then runs two cells
  out so the four building approaches stay inside it. A second run starts
  after leaving the Wall tool, because the tip cannot jump to the other branch.
- Water on the southwest is not a wall cell. It still blocks walking, which
  is why that corner has no palisade.
