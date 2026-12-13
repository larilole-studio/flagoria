# Upgrade a tower in place

Drive: drives/tower_upgrade.gd
Source: Scripts/mechanics/defense/defense_upgrades.gd
Source: Scripts/mechanics/defense/defense_stats.gd
Source: Scripts/mechanics/structures/building_levels.gd

Select the flag on an owned defense tower to open its anchored upgrade tooltip. The level label is also visible on the tower. The tooltip shows the next price and any shortage with resource stickers. Upgrade stays visible and dimmed when the player cannot afford it. At Ballista (Lv 3) the tooltip shows Max level.

| Level | Cost to reach | Range, damage, and max HP above Lv 1 |
| --- | --- | --- |
| Lv 1 | Base placement cost | Uses the existing base stats |
| Lv 2 | 10 wood and 8 stone | +16 px, +1 damage, +20 max HP |
| Ballista (Lv 3) | 20 wood and 16 stone | +48 px, +2 damage, +64 max HP |

Fire rate stays the same at each level. Upgrading adds the max HP gain to current HP and preserves existing damage. The host checks the owner, funds and requested level. Connected peers receive the approved level and HP. The existing placement data carries both values to late joiners and restored worlds.

## Verification

- `test_tower_upgrade_purchase_and_save` checks skipped levels, ownership, duplicate purchases, insufficient funds, the level cap, exact costs, damage retention and a Ballista (Lv 3) save round trip.
- `test_upgraded_tower_fire` checks the new firing ranges and hit damage at Lv 2 and Ballista (Lv 3).
- `test_ballista_placement_two_players` checks both client purchases, duplicate and skipped-level requests, live replication and a late join at Ballista (Lv 3).
- `bin/launch.sh drives/tower_upgrade.gd --display` builds a wooden tower, checks the visible disabled action and stone shortage, buys both upgrades, and checks the max-level tooltip. The registered Upgrade button is checked against the tooltip and viewport at 1920×1080, 2400×1080, 960×540 and 1080×1920, including edge placement. The drive sets up a fixed raid approach and one live raider. The raider enters the Ballista (Lv 3) firing range, takes a three-damage shot outside the Lv 2 radius and dies. The drive captures `upgrade-shortage`, `upgrade-available`, `tower-level-2`, `ballista-level-3`, `long-range-raid-shot` and `raid-repelled`.
