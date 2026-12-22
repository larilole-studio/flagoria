# Team cloth badges

Drive: drives/building_appearance.gd
Also driven by: drives/team_cloth_badges.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/structure_owner_cloth.gd
Source: Scripts/mechanics/structures/structure_placer.gd

Owned castles, mines, sawmills, towers and ballistas show the owner’s cloth ramp and emblem. The emblem sits on the castle banner, rock face, beam or front of the defense through plot rotation. Ownership and roster updates refresh the display. Neutral buildings and creature towers keep their existing treatment.

- Run `bin/launch.sh drives/building_appearance.gd --display` for the two-owner fixture. Compare the `day-rotations-*` and `night-rotations-*` screens. Inspect the banner and badges on both owners’ castles, towers, ballistas, mines and sawmills and check the casts and non-cloth materials. Time cost: about 10 seconds.

- Run `bin/launch.sh drives/team_cloth_badges.gd --display` from the verification skill directory. Build a tower and upgrade it to Ballista. `ballista-team-cloth.png` shows the blue badge and the separate cool tint of the defense.
- The existing tower capture test checks the owner update on peers. The defense tower upgrade test checks that the host and a late joiner reconstruct the same placement owner.
