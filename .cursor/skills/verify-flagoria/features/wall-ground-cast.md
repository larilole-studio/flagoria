# Wall and enclosure ground casts

Drive: drives/wall_ground_cast.gd
Source: Scripts/mechanics/walls/wall_casts.gd
Source: Scripts/mechanics/walls/wall_builder.gd

Palisades, upgraded stone walls and the stone walls of barracks cast a four-pixel
southeast shadow from their feet. Runs, corners and bastion collars share one
flat shadow color. The gate passage and the ground inside an enclosed ring
stay clear. Cracked or chipped wall faces still have their original footing.
Repeating wall feet use shared, pre-baked strips of two or four cells.
The same footprint atlas is reused across maps.
Removing a segment removes its cast and updates the cast at the exposed ends.

Host a world and use the Buildings picker to place a bastion, add a palisade
run and turn a corner. Tap the middle wall in interact mode to make an owned
gate, walk through it and tap it again to restore the wall. Use the sword to
crack and remove it. Place and enter the barracks from its
southern gates. The barracks can still train soldiers.

- **Player drive** `bin/launch.sh drives/wall_ground_cast.gd --display` uses
  seed 11 and the default zoom. Review the bastion join and bend, gate states,
  damaged and removed wall, and both enclosure approaches and interiors.
- **Profile fixture** `bin/launch.sh drives/wall_cast_profile.gd --display`
  holds a fixed camera on 100 walls at the default zoom. It compares two
  interleaved 15-second samples per variant with the wall cast canvas hidden
  and visible. It reports CPU and GPU render medians and p95 deltas, canvas
  draw calls and steady-state cast redraws. The p95 budget is 0.5 ms and the
  cast canvas should not redraw during a sample.

Also driven by: drives/structure_ground_cast_fade.gd

Also driven by: drives/tree_ground_cast.gd

See [Structure ground casts through the day/night cycle](./structure-ground-cast-fade.md)
for the fixed-camera phases and late-join evidence.
