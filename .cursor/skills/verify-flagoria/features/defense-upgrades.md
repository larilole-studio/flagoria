# Upgrade a tower in place

Drive: drives/tower_upgrade.gd
Source: Scripts/mechanics/defense/defense_upgrades.gd
Source: Scripts/mechanics/defense/defense_stats.gd

Select the flag on an owned wooden tower or ballista to open its anchored upgrade tooltip. The tooltip shows the price and any shortage with resource icons. Upgrade stays visible and dimmed when the player cannot afford it. Upgrade spends 10 wood and 8 stone once, adding 20 current and maximum HP, 16 px of range and 1 damage. A cyan plus marks the upgraded tower. The host validates the purchase and sends the level and HP to connected peers. The saved placement carries the level, HP and marker to late joiners and restored worlds.

## Verification

- `test_tower_upgrade_purchase_and_save` checks ownership, repeat purchase rejection, exact costs, damage retained after upgrading and the restored marker.
- `test_upgraded_tower_fire` checks that the upgraded tower hits a target beyond its old radius and deals the increased damage.
- `test_ballista_placement_two_players` checks that a client spends the upgrade price exactly once and that both connected players and a late joiner see the upgraded defense.
- `bin/launch.sh drives/tower_upgrade.gd --display` places a wooden tower using the wood-only grant, selects its flag, then funds and buys the upgrade. `WorldTooltipBounds.check` checks the Upgrade button against the tooltip and viewport in both the stone shortage and funded states. The drive verifies the displayed price and the button's accessible price. It captures `upgrade-shortage`, `upgrade-available`, and `tower-upgraded`.
