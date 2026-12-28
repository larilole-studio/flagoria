# Twin-Tier Garrison Watchtowers

Drive: drives/tower_garrison.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/structure_owner_cloth.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/building_health.gd
Source: Scripts/mechanics/building/castle_progression.gd

Wooden towers keep their silhouette through Lv 5, including the Lv 3 Ballista.
At Lv 6, a stone battery with arrow slits and a recessed watch-box replaces
the wooden tower. At Lv 11, the watch-box rises above a taller battery with
a corner brazier and owner banner. All three tiers use the same footprint and
wall joins. The banner follows the current owner. Each tier casts a shared
static southeast shadow.

The displayed fixture captures Lv 1, Lv 6 and Lv 11 side by side
(`garrison-tiers`), their shots against live raiders (`garrison-volley`),
and the Lv 15 blue, red, neutral and mob towers (`garrison-owner-variants`).
It checks the damage and reload interval on each firing tower.
`test_building_seam_placement` checks that a Lv 15 home tower
meets the Castle prerequisite.

Expected time cost is about five seconds for the fixture. The balance,
save and peer checks extend the existing [tower upgrade](defense-upgrades.md)
runs.
