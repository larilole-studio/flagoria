# Defend a base against a raid wave

Drive: drives/wave_defense.gd
Source: Scripts/mechanics/defense/tower_guns.gd
Source: Scripts/mechanics/defense/defense_stats.gd
Source: Scripts/mechanics/defense/defense_upgrades.gd
Source: Scripts/mechanics/structures/building_health.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/mobs/raid_director.gd
Source: Scripts/mechanics/mobs/raid_step.gd

The wave drive selects Medium before hosting to use its seeded tower sites and firing lane.

Run `./.cursor/skills/verify-flagoria/bin/launch.sh drives/wave_defense.gd --display`. The host starts a seeded world and builds two wooden towers through the Buildings picker. A client joins through the address and Join controls. The host assigns two fixture raiders to the front tower using the same raid order as the raid director. The host simulates the raid and tower combat.

The host and client each capture the approaching raid, an arrow in flight, a damaged tower, a dying raider and the cleared site with both towers standing. A third player joins after combat and checks both towers' HP and the absence of the defeated raiders. The screenshots share the run's evidence directory. The drive fails unless both peers observe all five moments and the late joiner receives the cleared state.

The isolated fixture uses a short firing range and a fixed raider roster so the tower takes visible damage before the wave clears.
