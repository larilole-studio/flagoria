Drive: drives/tree_canopies.gd
Source: Scripts/world/world_chunks.gd

# Generated tree canopies (#966)

Generated oaks, bushy trees, small pines and birches have wider or taller
canopies drawn on the pixel grid. Their trunks, tile coordinates and collision
remain at the original anchors. Chopping swaps in hit frames based on the
larger canopies.

The player-path drive captures the hero, starting castle and generated trees
after starting a world with seed 11. The before and after captures use the same map settings.
The chop-trees drive and existing sprout and pathing tests cover the behavior
around the updated art. Wide biome renders for seeds 11, 42 and 99 verify that
each biome still has coverage.
