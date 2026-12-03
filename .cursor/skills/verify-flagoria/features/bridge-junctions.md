# Plank bridge corners and junctions

Drive: drives/bridge_junctions.gd
Also driven by: drives/two_player/construction_passage.gd
Source: Scripts/mechanics/bridges/bridge_builder.gd
Source: Scripts/world/bridge_junction_tiles.gd

A plank cell with perpendicular bridge neighbors shows an L, T or cross.
Boards turn or meet in the center and keep the shallow edge of the deck.
A T suffix names the missing side, and the placed junction uses its
walkable water tile. Straight runs and their shore ends use their current tiles.

The display fixture places an L and a T in the sea below the starting
castle. Look for boards joining across the junction tile in both shapes.
`test_bridge_junctions` checks all orientations, walkability, save restore,
and restoration from a snapshot carrying the old straight atlas coordinates.

The [paired construction drive](./build-sync.md) adds a side plank to a client-built deck and removes it again. Both peers must agree on the T-junction and the restored straight deck.
