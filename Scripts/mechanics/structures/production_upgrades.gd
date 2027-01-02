class_name ProductionUpgrades
extends Node
## Authoritative production purchases and level replication.

signal dormant_production(owner: int, amount: Vector2i)

var _pending: Dictionary[int, Vector2i] = {}
var _local_pending := Vector2i.ZERO

@onready var _map: TileMap = $"../worldMap"
@onready var _interaction: Interaction = $"../Interaction"
@onready var _inventory: Inventory = $"../../Inventory"
@onready var _health: BuildingHealth = $"../BuildingHealth"
@onready var _land: LandScore = $"../LandScore"


func placement(id: int) -> Dictionary:
	return _map._structures.placement_details(id)


func upgrade(id: int, garrison := false) -> void:
	if multiplayer.is_server():
		host_upgrade(id, multiplayer.get_unique_id(), garrison)
	else:
		request_upgrade.rpc_id(1, id, garrison)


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


func host_upgrade(id: int, peer_id: int, garrison := false) -> bool:
	if not multiplayer.is_server():
		return false
	var entry := placement(id)
	var kind: String = entry.get("name", "")
	var next := int(entry.get("upgrade_level", 0)) + 1
	var perk := CastleProgression.tier_choice_bit(next) if kind == BuildCosts.CASTLE else 0
	if (
		entry.get("owner") != peer_id
		or (garrison and perk == 0)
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
	var choices := int(entry.get("garrison_tiers", 0)) | (perk if garrison else 0)
	if not _map._structures.set_upgrade_level(id, next, hp, choices):
		if local:
			BuildCosts.credit(_inventory, price)
		return false
	if not local:
		_interaction.issue_charge(peer_id, price)
	if not multiplayer.get_peers().is_empty():
		_apply_upgrade.rpc(id, next, hp, choices)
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
func request_upgrade(id: int, garrison := false) -> void:
	host_upgrade(id, multiplayer.get_remote_sender_id(), garrison)


@rpc("authority", "reliable", "call_remote")
func _apply_upgrade(id: int, upgrade: int, hp: int, garrison_tiers: int) -> void:
	_map._structures.set_upgrade_level(id, upgrade, hp, garrison_tiers)


func stockpile_for(owner: int) -> Vector2i:
	if multiplayer.is_server():
		return _pending.get(owner, Vector2i.ZERO)
	return _local_pending if owner == multiplayer.get_unique_id() else Vector2i.ZERO


func deposits_directly(entry: Dictionary) -> bool:
	return _land.covers_cell(entry["owner"], entry["anchor"])


func accrue_production(entry: Dictionary, amount: Vector2i) -> void:
	var owner := int(entry["owner"])
	if not multiplayer.is_server() or owner <= 0:
		return
	if deposits_directly(entry):
		if owner == multiplayer.get_unique_id():
			BuildCosts.credit(_inventory, amount)
		elif owner in multiplayer.get_peers():
			_inventory.record_peer_credit(owner, amount)
			_receive_credit.rpc_id(owner, amount, false)
		else:
			dormant_production.emit(owner, amount)
		return
	var pending := stockpile_for(owner)
	var next := pending + amount.min(Tuning.PRODUCTION_STOCKPILE_CAP - pending)
	if next == pending:
		return
	_pending[owner] = next
	if owner in multiplayer.get_peers():
		_receive_stockpile.rpc_id(owner, next)


func rebind_stockpile(from: int, to: int) -> void:
	if from != to and _pending.has(from):
		_pending[to] = _pending[from]
		_pending.erase(from)


func capture_stockpiles() -> Dictionary[int, Vector2i]:
	return _pending.duplicate()


func restore_stockpiles(pending: Dictionary) -> void:
	_pending.assign(pending)
	_local_pending = Vector2i.ZERO


func collect_production(id: int) -> void:
	if multiplayer.is_server():
		host_collect_production(id, multiplayer.get_unique_id())
	else:
		_request_collect_production.rpc_id(1, id)


func host_collect_production(id: int, peer_id: int) -> bool:
	if not multiplayer.is_server():
		return false
	var entry := placement(id)
	var kind: String = entry.get("name", "")
	if (
		entry.get("owner") != peer_id
		or not BuildingLevels.is_producer(kind)
		or deposits_directly(entry)
		or not within_reach(entry, peer_id)
	):
		return false
	var amount := take_stockpile(peer_id)
	if amount == Vector2i.ZERO:
		return false
	if peer_id == multiplayer.get_unique_id():
		BuildCosts.credit(_inventory, amount)
	else:
		_inventory.record_peer_credit(peer_id, amount)
		_receive_credit.rpc_id(peer_id, amount, true)
	return true


func take_stockpile(peer_id: int) -> Vector2i:
	if not multiplayer.is_server():
		return Vector2i.ZERO
	var amount := stockpile_for(peer_id)
	_pending.erase(peer_id)
	return amount


@rpc("any_peer", "reliable", "call_remote")
func _request_collect_production(id: int) -> void:
	host_collect_production(id, multiplayer.get_remote_sender_id())


@rpc("authority", "reliable", "call_remote")
func _receive_stockpile(pending: Vector2i) -> void:
	_local_pending = pending


@rpc("authority", "reliable", "call_remote")
func _receive_credit(amount: Vector2i, collected: bool) -> void:
	if collected:
		_local_pending = Vector2i.ZERO
	BuildCosts.credit(_inventory, amount)
