# Team cloth badges

Drive: drives/team_cloth_badges.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/structure_placer.gd

Owned mines, sawmills, bastions and ballistas carry a small split-tail cloth badge. It uses the same blue or red ramp as the flags. The badge stays on the rock face, beam or front of the defense through plot rotation and changes color with ownership. Neutral buildings have no team cloth badge.

- Run `bin/launch.sh drives/team_cloth_badges.gd --display` from the verification skill directory. Build a tower and upgrade it to Ballista. `ballista-team-cloth.png` shows the blue badge and the separate cool tint of the defense.
- The existing tower capture test checks the owner update on peers. The defense tower upgrade test checks that the host and a late joiner reconstruct the same placement owner.
