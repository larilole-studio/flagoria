# Upgrade a tower in place

Drive: drives/tower_upgrade.gd
Also driven by: drives/tower_garrison.gd
Source: Scripts/mechanics/defense/defense_upgrades.gd
Source: Scripts/mechanics/defense/defense_stats.gd
Source: Scripts/mechanics/structures/building_levels.gd

Tap the flag, body or roof of an owned tower to open its anchored upgrade tooltip. Hold there for about 0.4 seconds to toggle the range ring. The level label is also visible on the tower. The tooltip shows the next price and any shortage with resource stickers. Upgrade stays visible and dimmed when the player cannot afford it. At Lv 15 the tooltip shows Max level. Tap clear ground to dismiss the tooltip and range ring. [Tap the tower again](./defense-popup-taps.md) to inspect the upgraded stats.

| Level | Cost to reach | Range, damage, and max HP above Lv 1 |
| --- | --- | --- |
| Lv 1 | Base placement cost | Uses the existing base stats |
| Lv 2 | 10 wood and 8 stone | +16 px, +1 damage, +20 max HP |
| Ballista (Lv 3) | 20 wood and 16 stone | +48 px, +2 damage, +64 max HP |

After Ballista, each purchase adds another 8 px range and 24 max HP, and cuts reload by 0.09 seconds. Unit damage rises through Lv 5. At Lv 6, the tower trades unit damage for [siege defense](tower-roles.md). The Ballista adds 0.9 seconds to the wooden tower reload. Prices rise by 10 wood and 8 stone per purchase, reaching 140 wood and 112 stone for Lv 15. Upgrading adds the max HP gain to current HP and preserves existing damage. The host checks the owner, funds and requested level. Connected peers receive the approved level and HP. The existing placement data carries both values to late joiners and restored worlds.

## Verification

- `test_tower_upgrade_purchase_and_save` checks skipped levels, ownership, duplicate purchases, insufficient funds, the level cap, exact costs, damage retention and a damaged Lv 15 save round trip.
- `test_upgraded_tower_fire` checks the new firing ranges and hit damage at Lv 2 and Lv 3.
- `test_tower_selection_clears_on_structure_replace` checks that replacing placements clears the old selection even when the replacement keeps the same ID. The player can select the flag again.
- `test_ballista_placement_two_players` checks client purchases, duplicate and skipped-level requests, live replication through Lv 15, touch dismissal at Ballista and a late join at Lv 15.
- `bin/launch.sh drives/tower_upgrade.gd --display` builds a wooden tower, checks the visible disabled action and stone shortage, buys both upgrades by touch, and checks the Ballista tooltip with its Lv 4 quote. It taps empty ground after both upgrades, opens Buildings after Lv 3, and checks that the tooltip and ring stay closed while placing a second wooden tower for 24 wood. The registered Upgrade button is checked against the tooltip and viewport at 1920×1080, 2400×1080, 960×540 and 1080×1920, including edge placement. The drive sets up a fixed raid approach and one live raider. The raider enters the Lv 3 firing range, takes a three-damage shot outside the Lv 2 radius and dies. The drive captures `upgrade-shortage`, `upgrade-available`, `tower-level-2`, `ballista-level-3`, `level-2-ground-tap`, `level-3-ground-tap`, `level-3-build-menu`, `level-3-after-building`, `long-range-raid-shot` and `raid-repelled`.
