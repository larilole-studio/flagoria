# Compact Gatehouse ground casts

Drive: drives/castle_ground_cast.gd
Source: Scripts/mechanics/structures/castle_casts.gd
Source: Scripts/mechanics/structures/structure_art.gd

The Compact Gatehouse casts southeast from its masonry plinth. New castles place upright. On legacy rotated plots, the footing follows the recorded rotation and the cast keeps its world direction. The stair approach stays clear. Wall joins share the plinth atlas.

The displayed fixture shows both teams, all four rotations and a palisade join in `castle-plinths.png`. The castle sync and castle siege drives cover the host and peer views and capture at the gate.

Set `FLAGORIA_CASTLE_CAST_PROFILE=1` for the fixture's fixed-camera comparison. It measures 30 seconds per variant.

The castle terrain drive checks the native ground beneath and beside the same footprint.

Also driven by: drives/structure_ground_cast_fade.gd

See [Structure ground casts through the day/night cycle](./structure-ground-cast-fade.md)
for the fixed-camera phases and late-join evidence.
