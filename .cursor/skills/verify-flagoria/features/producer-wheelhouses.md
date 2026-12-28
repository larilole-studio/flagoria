# Sawmill and Stone Mine Wheelhouses

Source: Scripts/mechanics/structures/building_levels.gd
Source: Scripts/mechanics/structures/placement_production.gd
Source: Scripts/mechanics/structures/production_upgrades.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/wheelhouse_art.gd

Drive: drives/producer_wheelhouses.gd

The fixture places sawmills on the left and stone mines on the right, with
levels 1, 6 and 11 from top to bottom. Check the timber stacks, ore carts,
flywheels and their ground casts in the displayed gameplay screenshot.

The balance test checks prices, the level 15 cap and displayed rates. Save tests
check the level 15 payout after reload. The two-peer production scenario checks
remote purchases, host-authoritative payout and the late-join upgrade snapshot.
