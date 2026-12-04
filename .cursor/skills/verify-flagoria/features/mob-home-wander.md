# Mob home wandering

Drive: drives/mob_home_wander.gd
Source: Scripts/mechanics/mobs/mob.gd

Each mob uses its spawn as an anchor and draws a radius and destinations with its own seeded RNG. Wandering uses home ground and the usual feet clearance. A mob pauses after reaching a destination or meeting a block, then chooses another destination. Chase and raid still take priority.

Run `bin/launch.sh drives/mob_home_wander.gd --display`. The seed-11 fixture spawns nine slimes at distinct anchors in a three-by-three patch. It records mean nearest-neighbor distance and the count of pairs less than one tile apart at one-second intervals for 30 simulated seconds. It also checks that each mob walks and then pauses, stays within its own area, and that the group has different radii. Captures show the starting anchors and the spread at the end of the sample window.
