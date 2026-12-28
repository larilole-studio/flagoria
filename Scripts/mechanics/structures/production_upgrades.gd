extends Node
## Authoritative production purchases and level replication.

@onready var _map: TileMap = $"../worldMap"
@onready var _interaction: Interaction = $"../Interaction"
@onready var _inventory: Inventory = $"../../Inventory"
@onready var _health: BuildingHealth = $"../BuildingHealth"


func placement(id: int) -> Dictionary:
	return _map._structures.placement_details(id)


func upgrade(id: int) -> void:
	if multiplayer.is_server():
		host_upgrade(id, multiplayer.get_unique_id())
	else:
		request_upgrade.rpc_id(1, id)


func forge(id: int) -> void:
	if multiplayer.is_server():
		host_forge(id, multiplayer.get_unique_id())
	else:
		request_forge.rpc_id(1, id)


func within_reach(entry: Dictionary, peer_id: int) -> bool:
	var body := get_parent().get_node_or_null(str(peer_id)) as Node2D
	if body == null or Interaction.player_dead(body):
		return false
	return (
		body.global_position.distance_to(_interaction.cell_center(entry["anchor"]))
		<= (Interaction.REACH + Interaction.REACH_SLACK)
	)


func host_upgrade(id: int, peer_id: int) -> bool:
	if not multiplayer.is_server():
		return false
	var entry := placement(id)
	var kind: String = entry.get("name", "")
	var next := int(entry.get("upgrade_level", 0)) + 1
	if (
		entry.get("owner") != peer_id
		or not BuildingLevels.supports(kind)
		or not BuildingLevels.valid_upgrade(kind, next)
		or not within_reach(entry, peer_id)
		or _health.hp(id) <= 0
	):
		return false
	var price := BuildingLevels.price(kind, next)
	var local := peer_id == multiplayer.get_unique_id()
	var funds := BuildCosts.balance(_inventory) if local else _inventory.peer_balance(peer_id)
	if not BuildCosts.shortage(funds, price).is_empty():
		return false
	if local and not BuildCosts.charge(_inventory, price):
		return false
	var hp := _health.hp(id)
	if entry["name"] == "castle":
		hp += BuildingLevels.CASTLE_HP_PER_UPGRADE
	if not _map._structures.set_upgrade_level(id, next, hp):
		if local:
			BuildCosts.credit(_inventory, price)
		return false
	if not local:
		_interaction.issue_charge(peer_id, price)
	if not multiplayer.get_peers().is_empty():
		_apply_upgrade.rpc(id, next, hp)
	return true


func host_forge(id: int, peer_id: int) -> bool:
	if not multiplayer.is_server():
		return false
	var entry := placement(id)
	if (
		entry.get("owner") != peer_id
		or not BuildingLevels.can_forge(entry.get("name", ""), entry.get("upgrade_level", 0))
		or not within_reach(entry, peer_id)
		or _health.hp(id) <= 0
	):
		return false
	var health := get_parent().get_node_or_null("%d/Health" % peer_id) as PlayerHealth
	if health == null or health.armour >= PlayerHealth.MAX_ARMOUR:
		return false
	var price := BuildingLevels.FORGE_PRICE
	var local := peer_id == multiplayer.get_unique_id()
	var funds := BuildCosts.balance(_inventory) if local else _inventory.peer_balance(peer_id)
	if (
		not BuildCosts.shortage(funds, price).is_empty()
		or (local and not BuildCosts.charge(_inventory, price))
	):
		return false
	if not health.grant_armour(BuildingLevels.FORGE_HALF_HEARTS):
		if local:
			BuildCosts.credit(_inventory, price)
		return false
	if not local:
		_interaction.issue_charge(peer_id, price)
	return true


@rpc("any_peer", "reliable", "call_remote")
func request_forge(id: int) -> void:
	host_forge(id, multiplayer.get_remote_sender_id())


@rpc("any_peer", "reliable", "call_remote")
func request_upgrade(id: int) -> void:
	host_upgrade(id, multiplayer.get_remote_sender_id())


@rpc("authority", "reliable", "call_remote")
func _apply_upgrade(id: int, upgrade: int, hp: int) -> void:
	_map._structures.set_upgrade_level(id, upgrade, hp)
