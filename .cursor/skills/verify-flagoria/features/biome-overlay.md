# Biome overlay

Drive: drives/biome_overlay.gd

Source: Scripts/ui/biome_overlay.gd

Press F3 during play to show the biome and tile coordinates at the player's feet.
Bounded worlds also show the number of tiles to the edge. Press F3 again to close
the overlay.

The display drive opens the overlay, walks one or more tiles and verifies that the
coordinates change. It then closes the overlay. Run the same drive on another
seed to capture it over a different biome.
