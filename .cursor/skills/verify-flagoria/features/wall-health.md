# Wall health and breach feedback

Drive: drives/wall_health.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/walls/wall_impact.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/player/player_combat.gd
Source: Scripts/mechanics/combat/bomb_throws.gd

Level 1 palisades have 14 HP, level 6 stone walls have 28 HP, and level 11
Ironbound walls have 42 HP. A sword strike
deals 3 wall damage and the standard bomb deals 6 per wall tile in its blast.
Raiders still deal 1 HP per hit. Damage and removal are host-authoritative.
Named placements have their own [building health](./building-health.md).

A wall hit flashes, shakes, scatters material-colored chips, and briefly shows
an HP bar above the tile. The bar finishes fading about 2.5 seconds after the
latest hit. Below about 30% HP, branching fractures persist while the wall
stands. Near-breach strikes have a stronger crack sound.

Upgrading raises maximum HP by 2 or 3 and preserves the damage already dealt. Saves retain
explicit remaining HP, including older damaged walls, and load walls without a
saved HP at full health.

## Verification

- **Focused tests.** `test_wall_health_damage_and_save` exercises 14 and 28 HP,
  damage persistence, clamping, and collision. `test_structure_wall_classification`
  checks which wall shapes block movement and count toward city perimeters.
  `test_wall_break_two_players` covers hit replication, removal, and late-join
  state. The upgrade sync test covers damaged upgrades, and the bomb test covers
  blast damage and radius.
- **Displayed fixture.** Run `bin/launch.sh drives/wall_health.gd --display`.
  The fixture places straight runs nearby. The player walks into reach and
  swings through the attack control. For all three tiers, the drive checks
  starting HP, each sword hit, the bar on hit, its fade while critical, and
  removal. Screenshots show intact, hit, critical, critical idle, and breach.
