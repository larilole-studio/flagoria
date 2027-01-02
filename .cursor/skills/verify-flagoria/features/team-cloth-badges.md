# Team cloth badges

Drive: drives/building_appearance.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/structure_owner_cloth.gd
Source: Scripts/mechanics/structures/structure_placer.gd

Owned castles, mines, sawmills, towers and ballistas show the owner’s cloth ramp and emblem. Castles carry the emblem on the roof pennant. Towers and ballistas carry it on the capture flag above the roof. Mines and sawmills carry it on a badge mounted to the rock face or beam. Ownership and roster updates refresh the display through plot rotation.

- Run `bin/launch.sh drives/building_appearance.gd --display` for the two-owner fixture. Compare the `day-rotations-*` and `night-rotations-*` screens. Inspect the flags, producer badges, casts and building materials. In `day-upgraded-flags`, check the gold diamond and violet cross on the roof pennants and flags at tiers two and three. Check the façades for stray player emblems. Time cost: about 11 seconds.
- The existing tower capture test checks the owner update on peers. The defense tower upgrade test checks that the host and a late joiner reconstruct the same placement owner.
