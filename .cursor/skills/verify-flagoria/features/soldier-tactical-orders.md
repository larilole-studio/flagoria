# Soldier tactical orders

Drive: drives/soldier_tactical_orders.gd
Source: Scripts/ui/soldier_order_radial.gd
Source: Scripts/ui/soldier_move_mode.gd
Source: Scripts/player/soldier_command.gd
Source: Scripts/mechanics/npcs/soldier.gd
Source: Scripts/mechanics/npcs/soldier_formations.gd
Source: Scripts/mechanics/npcs/soldier_requests.gd
Source: Scripts/mechanics/npcs/soldier_saves.gd
Source: Scripts/mechanics/npcs/soldier_target.gd

Single-tap an order to read its explanation. Double-tap to confirm.

- Attack arms a long-press on an enemy soldier, player, mob or building. The squad engages that target until it is gone and holds afterward.
- Guard arms a long-press on a position. Soldiers defend the area around the assigned cells and return after engaging an enemy nearby.
- Regroup gathers living soldiers at distinct walkable cells near the player, then holds there.

The host validates targets and applies orders to living troops owned by the requesting player. Cancel or Escape clears an armed map order.

Run `bin/launch.sh drives/soldier_tactical_orders.gd --display`. The fixture checks all three single-tap explanations, double-tap confirmation, dispatch, and the resulting movements or damage. It captures the explanations, defended position, regrouped squad and focused attack.
