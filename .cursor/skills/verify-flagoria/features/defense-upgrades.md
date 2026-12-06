# Upgrade a tower in place

Drive: drives/tower_upgrade.gd
Source: Scripts/mechanics/defense/defense_upgrades.gd
Source: Scripts/mechanics/defense/defense_stats.gd

Select the flag on an owned wooden tower or ballista. Upgrade spends 10 wood and 8 stone once, adding 20 current and maximum HP, 16 px of range and 1 damage. A cyan plus marks the upgraded tower. The host validates the purchase and sends the level and HP to connected peers. The saved placement carries the level, HP and marker to late joiners and restored worlds.

## Verification

- `test_tower_upgrade_purchase_and_save` checks ownership, repeat purchase rejection, exact costs, damage retained after upgrading and the restored marker.
- `test_upgraded_tower_fire` checks that the upgraded tower hits a target beyond its old radius and deals the increased damage.
- `test_ballista_placement_two_players` checks that a client spends the upgrade price exactly once and that both connected players and a late joiner see the upgraded defense.
- `tower_upgrade.gd` places a ballista with the picker, selects its flag and buys the upgrade using the HUD button.

The Upgrade button pairs both HUD resource icons with the amounts it spends.
