# Produce wood at placed sawmills

Drive: drives/sawmill_production.gd
Source: Scripts/mechanics/structures/sawmill_production.gd
Source: Scripts/mechanics/structures/placement_production.gd
Source: Scripts/mechanics/structures/building_levels.gd
Source: Scripts/mechanics/structures/production_upgrades.gd
Source: Scripts/ui/resource_amounts.gd
Source: Scripts/ui/world_tooltip.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/structure_saves.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/tuning/tuning.gd
Source: Scripts/world/TileMap.gd
Source: Scripts/world/world_chunks.gd

At Level 1, a sawmill produces 6 wood every 30 seconds of host game time.
[Claimed land determines the payout](./production-stockpile.md). Production continues after the adjacent
resource is depleted and ends on demolition. Saves preserve each producer's
cycle phase. Older saves start a fresh cycle.

Replicas receive the host's phase on join, about once per second during
production, and at cycle completion. The paired animation drive collects
the first completed cycle through the building menu and checks the owner HUD.

- `test_sawmill_production_save` covers cycle boundaries, resource depletion,
  mid-cycle save and reload, legacy placement, and demolition.
- `test_sawmill_production_sync` covers staggered cycles, host authority,
  owner-only stockpile state and accrual after disconnect.

## Sawmill levels

Tap a nearby sawmill to see its level, output per minute, and the next
upgrade's price and increase. Levels 1 through 4 pay 12, 24, 36 and 48 wood
per minute. Level 2 costs 20 wood and 10 stone, Level 3 costs 40 wood and
20 stone, and Level 4 costs 60 wood and 30 stone. The host charges the
purchase and shares the level with peers. Legacy sawmills begin at Level 1,
and upgrades survive save and reload.

The sawmill production drive opens the menu, buys Level 2, and captures `sawmill-level-one` and `sawmill-level-two`. The save test restores an upgraded join snapshot, saves it again, and verifies the level and increased payout after reload.

`test_production_level_balance` checks the default rates and cap for both
producers through the public balance API (under 1 second in verify).

The menu pairs HUD resource icons with the numeric upgrade price and production rates.

The production drive checks the anchored tooltip with funds and with a visible, disabled Upgrade action when funds are short. The shared bounds assertion checks the card and action at the building and exercises the layout at all four viewport corners. Review display evidence at 1920×1080, 2400×1080, 960×540, and portrait 1080×1920.
