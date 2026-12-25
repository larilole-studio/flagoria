# Soldier tactical orders

Drive: drives/soldier_tactical_orders.gd
Source: Scripts/ui/soldier_controls.gd
Source: Scripts/ui/soldier_order_strip.gd
Source: Scripts/ui/soldier_move_mode.gd
Source: Scripts/player/soldier_command.gd
Source: Scripts/mechanics/npcs/soldier.gd
Source: Scripts/mechanics/npcs/soldier_formations.gd
Source: Scripts/mechanics/npcs/soldier_requests.gd
Source: Scripts/mechanics/npcs/soldier_saves.gd
Source: Scripts/mechanics/npcs/soldier_target.gd

Open **Orders** at the bottom of the HUD, press **4**, or tap an owned formation.
Tap on or near an owned squad to select it. Use the Orders arrows to cycle
through squads and **All**, or tap **All** directly to include every living
owned formation. Each scope shows its troop count, and rings highlight the
recipients on the map.

- **Split** sends part of a squad to [defend a separate point](soldier-group-split.md).
- **Defend** arms a map tap. Soldiers go to the position and defend around it.
- **Hold here** in the Defend prompt keeps recipients at their current positions.
- **Focus attack** arms a tap on an enemy. Soldiers focus it and hold afterward.
- **Follow** recalls the displayed recipients to the hero.

The map prompt identifies the order and troop count. Dragging sends no order.
Cancel or Escape clears the target prompt. If the selection changes while
aiming, choose the new scope and start again. A target rejected by the host
leaves the prompt available for retry.

Run `bin/launch.sh drives/soldier_tactical_orders.gd --display`. The client
joins a local fixture host and selects one of two separated formations. Review
`company-orders`, `scoped-defend-armed`, `company-defending`,
`scoped-focus-attack`, and `all-troops-follow`. The displayed drive checks
selective Defend, Hold, a rejected and retried Focus attack, All troops Follow,
and cancellation by drag, Cancel, and a vanished recipient. The existing
`test_soldier_orders_two_players` checks host ownership and replication.

The drive uses the walkable fixture helpers in
`drives/command_soldiers.gd`. `_test_soldier_command_host_rules`
checks ownership and rejected split counts. `_test_soldier_move_two_players`
checks host and client agreement on destination movement.
