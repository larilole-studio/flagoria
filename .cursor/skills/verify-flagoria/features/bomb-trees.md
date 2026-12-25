# Bomb clearing

Drive: drives/bomb_trees.gd
Source: Scripts/mechanics/combat/bomb_throws.gd
Source: Scripts/mechanics/trees/tree_cuts.gd
Source: Scripts/mechanics/trees/tree_sprouts.gd
Source: Scripts/world/TileMap.gd
Source: Scripts/world/world_chunks.gd
Source: Scripts/world/world_map_params.gd
Source: Scripts/world/birch_trees.gd

A bomb clears trees and pines with trunks inside the blast ellipse. It leaves no stump and awards zero wood. The generated tree stays gone across save/load. New trees can sprout in cleared cells through normal forest recovery.

- **Host seam.** `test_bomb_trees` checks the ellipse boundary, wood balance, and a save/load round trip.
- **Two peers.** `test_bomb_two_players` checks that both replicas see the clearing after throws from the host and client.
- **Displayed drive.** `bomb-trees-before` shows the standing trees within throw range. `bomb-trees-after` shows the cleared area after an aimed throw with real mouse input.
