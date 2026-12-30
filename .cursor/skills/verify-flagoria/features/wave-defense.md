# Defend a base against a raid wave

Drive: drives/wave_defense.gd
Source: Scripts/mechanics/defense/tower_guns.gd
Source: Scripts/mechanics/defense/defense_stats.gd
Source: Scripts/mechanics/defense/defense_upgrades.gd
Source: Scripts/mechanics/structures/building_health.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/mobs/raid_director.gd
Source: Scripts/mechanics/mobs/raid_step.gd

The wave drive selects Medium before starting the world to use its seeded tower sites and firing lane. Both tower sites leave room around existing buildings so the tower bases and castle walls are visibly separate.

Run `./.cursor/skills/verify-flagoria/bin/launch.sh drives/wave_defense.gd --display`. The host starts a seeded world. A client joins through the address and Join controls, then the host builds two wooden towers through the Buildings picker. The host assigns two fixture raiders to the front tower using the same raid order as the raid director. The host simulates the raid and tower combat.

The host and client each capture the approaching raid, an arrow in flight, a damaged tower, a dying raider and the cleared site with both towers standing. A third player joins after combat and checks both towers' HP and the absence of the defeated raiders. The screenshots share the run's evidence directory. The drive fails unless both peers observe all five moments and the late joiner receives the cleared state.

The isolated fixture uses a short firing range and a fixed raider roster so the tower takes visible damage before the wave clears.

## Placement checks

- `test_placement_overlap` checks that a tower, castle and guard post
  each reject a castle footprint and a free-standing palisade occupying a
  non-anchor tile.
- `test_placement_overlap_two_players` sends an in-range tower request over
  a palisade. The host and client both show the site empty and the client
  keeps its wood.
