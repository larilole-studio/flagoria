# Soldier routes toward mobs

Drive: drives/soldier_mob_path.gd
Source: Scripts/mechanics/npcs/soldier.gd

When a soldier's approach to a mob is blocked, it takes a nearby route using its usual feet clearance. The soldier still has to reach contact to hit the mob.

Run `bin/launch.sh drives/soldier_mob_path.gd --display`. The live fixture puts a solid tree between a soldier and a stationary slime. It checks that the soldier goes around the tree and hits the slime, and that the tree blocks the soldier's feet throughout. Captures show the stall on the baseline and the detour and hit with the fix.
