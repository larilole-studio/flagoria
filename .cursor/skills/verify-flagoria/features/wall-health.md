# Wall health and breach feedback

Drive: drives/wall_health.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/walls/wall_impact.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/player/player_combat.gd
Source: Scripts/mechanics/combat/bomb_throws.gd

Wooden palisades have 14 HP and stone walls have 28 HP. A sword strike
deals 3 wall damage and the standard bomb deals 8 per wall tile in its blast.
Raiders still deal 1 HP per hit. Damage and removal are host-authoritative.
Named placements have their own [building health](./building-health.md).

A wall hit flashes, shakes, scatters material-colored chips, and briefly shows
an HP bar above the tile. The bar finishes fading about 2.5 seconds after the
latest hit. Below about 30% HP, branching fractures persist while the wall
stands. Near-breach strikes have a stronger crack sound.

Upgrading adds 14 HP and preserves the damage already dealt. Saves retain
explicit remaining HP, including older damaged walls, and load walls without a
saved HP at full health.

## Verification

- **Focused tests.** Wall health and save/load exercise 14 and 28 HP, damage
  persistence, clamping, and collision. The two-peer wall tests cover hit and
  upgrade replication, removal, and late-join state. The bomb test covers the
  blast's wall damage and its radius.
- **Displayed fixture.** Run `bin/launch.sh drives/wall_health.gd --display`.
  The fixture places straight runs nearby. The player walks into reach and
  swings through the attack control. For both materials, the drive checks
  starting HP, each sword hit, the bar on hit, its fade while critical, and
  removal. Screenshots show intact, hit, critical, critical idle, and breach.
