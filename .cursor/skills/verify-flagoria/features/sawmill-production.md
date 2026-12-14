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

Each placed sawmill credits its connected owner directly after every 60 seconds
of host game time. The default payout is one wood. The Sawmill tuning category
controls the cycle length and payout. A disconnected owner's completed cycles
are skipped. Production continues after the neighboring tree is chopped and
ends when the sawmill is removed. Saves preserve each sawmill's cycle progress.
Legacy placements start with a full cycle remaining.

`map.sawmill_production.is_producing(placement_id)` reports whether the sawmill
can deliver to its owner.

- The display drive provides 15 starting stone and places a sawmill through
  Buildings. The before screen shows the sawmill, zero wood and zero stone.
  After one minute of host game time, the wood HUD shows one and the stone HUD
  still shows zero.
- `test_sawmill_production_save` checks cycle boundaries, tree removal,
  mid-cycle save and reload, demolition, and legacy placements.
- `test_sawmill_production_sync` uses two ENet peers to check owner-only credit
  and host authority. One advance after a disconnect pays the connected owner
  for multiple cycles and retains both placements' remainders. The disconnected
  owner receives no credit.

Replicas receive the host's elapsed phase on join, about once per second
during production, and at cycle completion. Placement starts production
automatically. Each completed cycle credits the owner directly.

- `test_client_production_chains_late_join` places both structures through client
  requests and checks host, client and late-join phases at 24 seconds, 59.5
  seconds and payout. Local replica ticks grant nothing. Both outputs go to the
  building client, while the host and late joiner retain their starting balances.
- The paired `drives/sawmill_anim.gd` takes client HUD snapshots before and
  after a full cycle (999 to 1000 wood) and verifies that the host receives no wood.


## Sawmill levels

Each player can place one sawmill. Tap a nearby sawmill to see its level, output per minute, and the next upgrade's price and increase. Level 2 costs 20 wood and 10 stone, and Level 3 costs 40 wood and 20 stone. They pay two and three times the base output. The host charges the purchase and shares the level with peers. Legacy sawmills begin at Level 1, and upgrades survive save and reload.

The sawmill production drive opens the menu, buys Level 2, and captures `sawmill-level-one` and `sawmill-level-two`. The save test restores an upgraded join snapshot, saves it again, and verifies the level and increased payout after reload.

The menu pairs HUD resource icons with the numeric upgrade price and production rates.

The production drive checks the anchored tooltip with funds and with a visible, disabled Upgrade action when funds are short. The shared bounds assertion checks the card and action at the building and exercises the layout at all four viewport corners. Review display evidence at 1920×1080, 2400×1080, 960×540, and portrait 1080×1920.
