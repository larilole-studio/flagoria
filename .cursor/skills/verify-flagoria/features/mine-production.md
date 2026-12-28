# Produce stone at placed mines

Drive: drives/mine_production.gd
Source: Scripts/ui/production_upgrade_popup.gd
Source: Scripts/mechanics/structures/mine_production.gd
Source: Scripts/mechanics/tuning/tuning.gd
Source: Scripts/mechanics/structures/building_levels.gd
Source: Scripts/mechanics/structures/production_upgrades.gd
Source: Scripts/ui/resource_amounts.gd
Source: Scripts/ui/world_tooltip.gd
Source: Scripts/mechanics/structures/placement_production.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/structure_saves.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/world/TileMap.gd
Source: Scripts/world/world_chunks.gd

At Level 1, a mine sends four stone directly to
its owner every 30 seconds of host game time. Completed cycles
are skipped while the owner is disconnected. Production continues after the
adjacent rock is depleted and ends on demolition. Saves preserve the elapsed
time in each mine's cycle. Older saves start at zero.

`map.mine_production.is_producing(placement_id)` reports whether a placed mine
can deliver to its owner.

- Drive `drives/mine_production.gd` under xvfb to place a mine through Buildings.
  The before screen shows the new mine and zero stone. The after screen shows
  the same mine and four stone after its first 30-second cycle.
- `test_mine_production_save` covers the first two boundaries, rock depletion,
  saving mid-cycle, loading a legacy placement and stopping on demolition.
- `test_mine_production_sync` checks staggered mines with two ENet peers,
  owner-only delivery, no production on the joiner clock and a disconnected owner's cycle.

Replicas receive the host's elapsed phase on join, about once per second
during production, and at cycle completion. Placement starts production
automatically. Each completed cycle credits the owner directly.

- `test_client_production_chains_late_join` places both structures through client
  requests and checks host, client and late-join phases at 24 seconds, 29.5
  seconds and payout. Local replica ticks grant nothing. Both outputs go to the
  building client, while the host and late joiner retain their starting balances.
- The paired `drives/mine_cart.gd` takes client HUD snapshots before and
  after a full cycle (0 to 4 stone) and verifies that the host receives no stone.


## Mine levels

Tap a nearby mine to see its level, stone per minute, and the next upgrade's
price and gain. Levels 1 through 4 pay 8, 16, 24 and 32 stone per minute.
Level 2 costs 25 wood and 15 stone, Level 3 costs 45 wood and 25 stone, and
Level 4 costs 65 wood and 35 stone. The mine's marker shows its current level.
The host applies upgrades, and the level is saved with the world and sent to
joining peers.

- `drives/mine_production.gd` buys all three upgrades through the building menu
  and checks the displayed prices and rates, the actual charges, and the
  Level 4 marker. The `mine-level-four` and `mine-level-four-payout` screens
  show 32/min and the HUD before and after a 16-stone payout. The extra cycle
  costs up to 30 seconds in the display drive.
- `test_production_level_balance` checks the default rates and cap for both
  producers through the public balance API (under 1 second in verify).
- `test_producer_contract_self_test` checks that the registered-producer contract rejects missing levels and missing purchase caps independently.
- `test_mine_production_save` checks the upgraded stone
  payouts, and Level 3 persistence through a world save and a join snapshot.

The menu pairs HUD resource icons with the numeric upgrade price and production rates.

The production drive checks the anchored tooltip with funds and with a visible, disabled Upgrade action when funds are short. The shared bounds assertion checks the card and action at the building and exercises the layout at all four viewport corners. Review display evidence at 1920×1080, 2400×1080, 960×540, and portrait 1080×1920.

The `test_place_mine_sync` scenario requests a production upgrade as the client and checks the level and debit on both peers.
