# Soldier tactical orders

Drive: drives/soldier_tactical_orders.gd
Source: Scripts/ui/soldier_controls.gd
Source: Scripts/ui/soldier_order_radial.gd
Source: Scripts/ui/soldier_move_mode.gd
Source: Scripts/player/soldier_command.gd
Source: Scripts/mechanics/npcs/soldier.gd
Source: Scripts/mechanics/npcs/soldier_formations.gd
Source: Scripts/mechanics/npcs/soldier_requests.gd
Source: Scripts/mechanics/npcs/soldier_saves.gd
Source: Scripts/mechanics/npcs/soldier_target.gd

Orders appears when the local player has living soldiers. The button tooltip and
radial header show their replicated order, or Mixed orders when they differ.
Single-tap an order to read its explanation. Double-tap to confirm.

- Attack arms a long-press on an enemy soldier, player, mob or building. Soldiers engage that target until it is gone and hold afterward.
- Guard arms a long-press on a position. Soldiers defend the area around their assigned cells and return after engaging an enemy nearby.
- Regroup gathers living soldiers at distinct walkable cells near the player, then holds there.
- Hold orders soldiers to stay at their current positions.

The host validates targets and applies orders to living troops owned by the
requesting player. On a client, a rejected long-press leaves the banner armed
for a retry. An accepted request clears the banner and shows the map marker.
Cancel or Escape clears an armed map order.

Run `bin/launch.sh drives/soldier_tactical_orders.gd --display`. The drive joins
a local fixture host through the Multiplayer menu and uses the client's Orders
button, radial, and map. Check the Guard, Hold, Regroup and Attack explanations,
the armed Guard banner, the defended and regrouped positions, and the Attack
banner still visible after a rejected target. The accepted Attack screenshot
shows the banner gone while the squad focuses on the enemy.

`test_soldier_orders_two_players` covers authority and replication at the
multiplayer seam. The host, owner, and observer agree within 1 px after Attack,
Guard, and Regroup. The observer receives a rejection for ordering the owner's
soldier. The owner receives rejections for invalid targets, and a late joiner
receives the explicit Hold and its position. The drive covers the HUD and input.
