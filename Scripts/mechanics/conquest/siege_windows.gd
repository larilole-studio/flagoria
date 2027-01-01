class_name SiegeWindows
extends Node

const OwnedState := preload("res://Scripts/net/owned_state.gd")
const WINDOW_SECONDS := 1800.0
const PERIMETER_RADIUS := 12
const RAID_BUDGET := 12

var _deadlines: Dictionary[String, float] = {}
var _raid_damage: Dictionary[int, int] = {}

@onready var _map: TileMap = $"../worldMap"
@onready var _upgrades: Node = $"../ProductionUpgrades"
@onready var _clock: Node = get_node("/root/DayNight")


func _ready() -> void:
	_map._structures.flags_removed.connect(_close_removed_castles)


func remaining(anchor: Vector2i) -> float:
	return maxf(0.0, _deadlines.get(WorldSave.cell_key(anchor), 0.0) - _now())


func is_active(anchor: Vector2i) -> bool:
	return remaining(anchor) > 0.0


func raid_damage_left(owner: int) -> int:
	return RAID_BUDGET - _raid_damage.get(owner, 0)


static func is_home(placement: Dictionary) -> bool:
	return (
		placement.get("start_castle", false)
		and placement.get("home_owner", placement["owner"]) == placement["owner"]
	)


func home_protected(placement: Dictionary) -> bool:
	return (
		is_home(placement)
		and placement["owner"] >= OwnedState.FIRST_DORMANT_OWNER
		and not is_active(placement["anchor"])
	)


func declare(placement_id: int) -> void:
	if multiplayer.is_server():
		host_declare(placement_id, multiplayer.get_unique_id())
	else:
		_request_declare.rpc_id(1, placement_id)


@rpc("any_peer", "reliable", "call_remote")
func _request_declare(placement_id: int) -> void:
	host_declare(placement_id, multiplayer.get_remote_sender_id())


func host_declare(placement_id: int, owner: int) -> bool:
	if not multiplayer.is_server():
		return false
	var placement: Dictionary = _upgrades.placement(placement_id)
	if (
		not is_home(placement)
		or placement["owner"] != owner
		or not _upgrades.within_reach(placement, owner)
	):
		return false
	return declare_on_attack(placement)


func declare_on_attack(placement: Dictionary) -> bool:
	if (
		not multiplayer.is_server()
		or placement.get("name") != "castle"
		or placement["owner"] <= 0
		or placement["owner"] >= OwnedState.FIRST_DORMANT_OWNER
		or is_active(placement["anchor"])
	):
		return false
	var key := WorldSave.cell_key(placement["anchor"])
	_deadlines[key] = _now() + WINDOW_SECONDS
	if not multiplayer.get_peers().is_empty():
		_receive_window.rpc(key, WINDOW_SECONDS)
	return true


func close(anchor: Vector2i) -> void:
	if not multiplayer.is_server():
		return
	var key := WorldSave.cell_key(anchor)
	if _deadlines.erase(key) and not multiplayer.get_peers().is_empty():
		_receive_window.rpc(key, 0.0)


func _close_removed_castles() -> void:
	if not multiplayer.is_server():
		return
	for key in _deadlines.keys():
		var anchor: Vector2i = WorldSave.parse_cell(key)
		if _map.structure_placement_at(anchor).get("name") != "castle":
			close(anchor)


func resume_owner(dormant_owner: int) -> void:
	if _raid_damage.erase(dormant_owner) and multiplayer.is_server():
		if not multiplayer.get_peers().is_empty():
			_receive_raid_damage.rpc(dormant_owner, 0)


func perimeter_damage(owner: int, cell: Vector2i, requested: int, hp: int) -> int:
	if owner < OwnedState.FIRST_DORMANT_OWNER:
		return requested
	for placement: Dictionary in _map.placed_structures().values():
		if not is_home(placement) or placement["owner"] != owner:
			continue
		var offset: Vector2i = cell - placement["anchor"]
		if absi(offset.x) + absi(offset.y) > PERIMETER_RADIUS:
			continue
		var minimum := 0 if is_active(placement["anchor"]) else 1
		var amount := mini(requested, mini(maxi(0, hp - minimum), raid_damage_left(owner)))
		if amount > 0:
			var used: int = _raid_damage.get(owner, 0) + amount
			_raid_damage[owner] = used
			if not multiplayer.get_peers().is_empty():
				_receive_raid_damage.rpc(owner, used)
		return amount
	return requested


func save_state() -> Dictionary:
	var deadlines := {}
	for cell in _deadlines:
		if _deadlines[cell] > _now():
			deadlines[cell] = _deadlines[cell]
	var budgets := {}
	for owner in _raid_damage:
		budgets[str(owner)] = _raid_damage[owner]
	if deadlines.is_empty() and budgets.is_empty():
		return {}
	return {"deadlines": deadlines, "raid_damage": budgets}


func restore(state: Dictionary) -> void:
	_deadlines.clear()
	_raid_damage.clear()
	var deadlines: Variant = state.get("deadlines")
	if deadlines is Dictionary:
		for key: String in deadlines:
			var end: Variant = deadlines[key]
			if (
				WorldSave.parse_cell(key) != null
				and (end is float or end is int)
				and is_finite(end)
			):
				_deadlines[key] = end
	var budgets: Variant = state.get("raid_damage")
	if budgets is Dictionary:
		for key: String in budgets:
			var owner := key.to_int()
			var amount: Variant = budgets[key]
			if (
				str(owner) == key
				and owner >= OwnedState.FIRST_DORMANT_OWNER
				and (amount is float or amount is int)
				and is_finite(amount)
			):
				_raid_damage[owner] = clampi(int(amount), 0, RAID_BUDGET)


func sync_to_peer(peer_id: int) -> void:
	for key in _deadlines:
		var seconds := _deadlines[key] - _now()
		if seconds > 0.0:
			_receive_window.rpc_id(peer_id, key, seconds)
	for owner in _raid_damage:
		_receive_raid_damage.rpc_id(peer_id, owner, _raid_damage[owner])


@rpc("authority", "reliable", "call_remote")
func _receive_raid_damage(owner: int, used: int) -> void:
	if used == 0:
		_raid_damage.erase(owner)
	else:
		_raid_damage[owner] = used


@rpc("authority", "reliable", "call_remote")
func _receive_window(key: String, seconds: float) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		if seconds > 0.0:
			_deadlines[key] = _now() + seconds
		else:
			_deadlines.erase(key)


func _now() -> float:
	return _clock.match_seconds if multiplayer.is_server() else Time.get_ticks_msec() / 1000.0
