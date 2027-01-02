# Bomb clearing

Drive: drives/bomb_trees.gd
Source: Scripts/mechanics/combat/bomb_throws.gd
Source: Scripts/mechanics/trees/tree_cuts.gd
Source: Scripts/mechanics/trees/tree_sprouts.gd
Source: Scripts/world/TileMap.gd
Source: Scripts/world/world_chunks.gd
Source: Scripts/world/world_map_params.gd
Source: Scripts/world/birch_trees.gd

A bomb clears trees, pines, and bushes whose cells are inside the blast ellipse. It leaves no stump and awards zero wood. Clearing persists across save/load. New trees can sprout in cleared cells through normal forest recovery.

- **Host seam.** `test_bomb_trees` checks the ellipse boundary, wood balance, and a save/load round trip.
- **Two peers.** `test_bomb_two_players` checks clearing after throws from the host and client, including bush removal on both players and after reloading the saved world.
- **Displayed drive.** `bomb-bush-before` shows a standing bush in throw range. `bomb-bush-after` shows the same area cleared by an aimed throw with real mouse input.
