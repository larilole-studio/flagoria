# Bastion and ballista ground casts

Drive: drives/defense_ground_cast.gd
Source: Scripts/mechanics/structures/defense_casts.gd
Source: Scripts/mechanics/structures/ground_cast.gd
Source: Scripts/mechanics/structures/structure_art.gd

Placed bastions and ballistas have a short, hard-edged southeast cast at their stone feet. The cast follows the terrain edge, leaves the south entrance clear and takes the world day/night tint. The structure's facing and ownership colors do not change the world-space cast direction or ink. Build previews and placed defenses use the same shadow-free tower texture. The two upright sprites share a single ground cast texture. The cast and its joins occupy one atlas. Coast clipping draws eligible regions from that shared texture.

Run `bin/launch.sh drives/defense_ground_cast.gd --display` from the verification skill directory. The drive builds two towers and upgrades one to Ballista at the default zoom and removes the ballista with Demolish.

- `tower-level-2.png` shows the tower before the final upgrade.
- `defenses-placed.png` shows both casts beside the stone feet.
- `ballista-demolished.png` shows the bare ground where the ballista stood and the remaining bastion cast.

The headless `test_tower_art_has_no_ground_shadow` checks the four ownership textures.

Use the displayed fixture `drives/defense_cast_profile.gd` for the fixed-camera 50-defense profile. It captures day, dusk and night at one camera position. It then samples the shared cast canvas hidden and visible for 30 seconds per variant.

Also driven by: drives/structure_ground_cast_fade.gd

See [Structure ground casts through the day/night cycle](./structure-ground-cast-fade.md)
for the fixed-camera phases and late-join evidence.
