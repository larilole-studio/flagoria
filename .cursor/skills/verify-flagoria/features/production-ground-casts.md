# Mine and sawmill ground casts

Drive: drives/production_ground_cast.gd
Source: Scripts/mechanics/structures/production_casts.gd
Source: Scripts/mechanics/structures/structure_art.gd

The mine and sawmill cast southeast from their visible footing at turn 0 for new builds and at the recorded turn for legacy rotated plots. The cast stays fixed through the production animation and leaves the opening clear. Wall attachments use pieces from the same atlas.

The fixture captures all four rotations through a production cycle, including a palisade join. It saves the world, reloads it and removes the production buildings. Compare the footing in `production-rotations.png`, `production-cycling.png` and `production-reloaded.png`. `production-demolished.png` shows the cleared ground.

Set `FLAGORIA_PRODUCTION_CAST_PROFILE=1` for the fixture's fixed-camera comparison. It measures 30 seconds per variant while production runs.

Also driven by: drives/structure_ground_cast_fade.gd

See [Structure ground casts through the day/night cycle](./structure-ground-cast-fade.md)
for the fixed-camera phases and late-join evidence.
