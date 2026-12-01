# Soldier routes toward enemy players and structures

Drive: drives/soldier_attack_path.gd
Source: Scripts/mechanics/npcs/soldier.gd

A soldier takes a nearby detour when an obstacle blocks its approach to an enemy hero or building. The host still chooses the target and resolves damage using the existing contact and building reach checks.

Run `bin/launch.sh drives/soldier_attack_path.gd --display`. The fixture observes a host soldier approach a joined peer across a solid tree, then approach an enemy barracks across a wall. It checks that the peer receives the soldier's position and health change, and that the barracks takes damage. The baseline stalls in both layouts.
