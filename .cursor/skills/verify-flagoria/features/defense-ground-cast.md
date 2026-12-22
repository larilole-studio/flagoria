# Tower and ballista ground casts

Drive: drives/defense_ground_cast.gd
Source: Scripts/mechanics/structures/structure_art.gd

Placed towers and ballistas cast southeast from the stone base. The [static shadow generator](../../../../docs/shadows.md) projects each tower sprite from contact row 60. The ballista uses the same silhouette as the tower. All placements using the same sprite share its cast texture, and the world clock controls the cast opacity.

Run `bin/launch.sh drives/defense_ground_cast.gd --display` from the verification skill directory. The drive builds two towers and upgrades one to Ballista at the default zoom and removes the ballista with Demolish.

- `tower-level-2.png` shows the tower before the final upgrade.
- `defenses-placed.png` shows both casts beside the stone feet.
- `ballista-demolished.png` shows the bare ground where the ballista stood and the remaining tower cast.

Run `drives/defense_cast_profile.gd` for the fixed-camera 50-defense profile.
It measures 30 seconds with the static layer visible and 30 seconds with it
hidden in the same game.
