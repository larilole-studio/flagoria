# Soldier routes around trees

Drive: drives/soldier_tree_path.gd
Source: Scripts/mechanics/npcs/soldier.gd

A follower that stalls against a tree checks nearby walkable cells and takes a short route around it. Commanded movement uses the same detour when blocked by a tree. A route uses the soldier's usual feet clearance, and the tree remains solid.

Run `bin/launch.sh drives/soldier_tree_path.gd --display`. The fixture puts a normal tree between a follower and its owner and verifies that the tree blocks the soldier's feet. On the baseline it reports the follower stalled. With the fix it captures `tree-detour` and confirms that a commanded return reaches its destination. Time cost is about 12 seconds.
