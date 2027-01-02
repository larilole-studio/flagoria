class_name SiegeWindows
extends Node

signal notification_received(message: String)

enum Encounter { PROTECTED_PERIMETER = 1, OWN_HOME_UNDER_SIEGE = 2 }

const OwnedState := preload("res://Scripts/net/owned_state.gd")
const WINDOW_SECONDS := 1800.0
const PERIMETER_RADIUS := 12
const RAID_BUDGET := 12
const PERIMETER_MINIMUM_HP := 1

var _deadlines: Dictionary[String, float] = {}
var _participants: Dictionary[String, Dictionary] = {}
var _raid_damage: Dictionary[int, int] = {}

@onready var _map: TileMap = $"../worldMap"
@onready var _upgrades: Node = $"../ProductionUpgrades"
@onready var _clock: Node = get_node("/root/DayNight")
@onready var _capture := get_node_or_null("../TowerCapture")


func _ready() -> void:
	_map._structures.flags_removed.connect(_close_removed_castles)
	set_process(false)


func _process(_delta: float) -> void:
	var now := _now()
	for key: String in _participants.keys():
		if _deadlines[key] <= now:
			close(WorldSave.parse_cell(key))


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


static func in_perimeter(anchor: Vector2i, cell: Vector2i) -> bool:
	var offset := cell - anchor
	return absi(offset.x) + absi(offset.y) <= PERIMETER_RADIUS


func encounters(player: Node2D, wanted: int) -> int:
	if _capture == null or not is_instance_valid(player) or not Mob.is_alive(player):
		return 0
	var peer_id := multiplayer.get_unique_id()
	var cell := _map.local_to_map(_map.to_local(player.global_position))
	var encountered := 0
	for castle_id: int in _capture.castle_ids():
		var castle: Dictionary = _upgrades.placement(castle_id)
		if not is_home(castle):
			continue
		var anchor: Vector2i = castle["anchor"]
		if castle["owner"] == peer_id:
			if wanted & Encounter.OWN_HOME_UNDER_SIEGE and is_active(anchor):
				encountered |= Encounter.OWN_HOME_UNDER_SIEGE
		elif (
			wanted & Encounter.PROTECTED_PERIMETER
			and in_perimeter(anchor, cell)
			and home_protected(castle)
		):
			encountered |= Encounter.PROTECTED_PERIMETER
		if encountered == wanted:
			break
	return encountered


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


func declare_on_attack(placement: Dictionary, attacker := 0) -> bool:
	if (
		not multiplayer.is_server()
		or placement.get("name") != "castle"
		or placement["owner"] <= 0
		or placement["owner"] >= OwnedState.FIRST_DORMANT_OWNER
		or is_active(placement["anchor"])
	):
		return false
	var anchor: Vector2i = placement["anchor"]
	var key := WorldSave.cell_key(anchor)
	if _participants.has(key):
		close(anchor)
	_deadlines[key] = _now() + WINDOW_SECONDS
	if not multiplayer.get_peers().is_empty():
		_receive_window.rpc(key, WINDOW_SECONDS)
	if attacker != 0 and is_home(placement):
		var participants := {"owner": placement["owner"], "attacker": attacker}
		_participants[key] = participants
		set_process(true)
		_notify_participants(participants, anchor, "started")
	return true


func close(anchor: Vector2i) -> void:
	if not multiplayer.is_server():
		return
	var key := WorldSave.cell_key(anchor)
	if _deadlines.erase(key) and not multiplayer.get_peers().is_empty():
		_receive_window.rpc(key, 0.0)
	if _participants.has(key):
		var participants: Dictionary = _participants[key]
		_participants.erase(key)
		set_process(not _participants.is_empty())
		_notify_participants(participants, anchor, "ended")


func _notify_participants(participants: Dictionary, anchor: Vector2i, transition: String) -> void:
	_notify_peer(participants["owner"], "Siege %s at your home castle." % transition)
	_notify_peer(
		participants["attacker"],
		"Siege %s at home castle (%d, %d)." % [transition, anchor.x, anchor.y]
	)


func _notify_peer(peer: int, message: String) -> void:
	if peer == multiplayer.get_unique_id():
		_receive_notification(message)
	elif multiplayer.get_peers().has(peer):
		_receive_notification.rpc_id(peer, message)


@rpc("authority", "reliable", "call_remote")
func _receive_notification(message: String) -> void:
	notification_received.emit(message)


func rebind_participant(from: int, to: int) -> void:
	for participants: Dictionary in _participants.values():
		for role: String in participants:
			if participants[role] == from:
				participants[role] = to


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
		if not in_perimeter(placement["anchor"], cell):
			continue
		var minimum := 0 if is_active(placement["anchor"]) else PERIMETER_MINIMUM_HP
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
	_participants.clear()
	set_process(false)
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
