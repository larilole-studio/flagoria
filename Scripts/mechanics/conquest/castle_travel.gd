class_name CastleTravel
extends Node


class Channel:
	var from_id: int
	var to_id: int
	var started_at: Vector2
	var ends: float

	func _init(origin: int, destination: int, at: Vector2, deadline: float) -> void:
		from_id = origin
		to_id = destination
		started_at = at
		ends = deadline


const CHECK_SECONDS := 0.15
const VISIT_RADIUS := 36.0
const MAX_WALK_STEP := 32.0
const MOVE_THRESHOLD := 1.0
const CASTLE := BuildCosts.CASTLE

var _state := CastleTravelState.new()
var _channels: Dictionary[int, Channel] = {}
var _viewers: Dictionary[int, int] = {}
var _last_position: Dictionary[int, Vector2] = {}
var _notices: Dictionary[int, String] = {}
var _sent: Dictionary[int, Dictionary] = {}
var _offer: Dictionary = {}
var _inspect_id := 0
var _check_left := 0.0
var _warp_sequence := 0

@onready var _map: TileMap = $"../worldMap"
@onready var _clock: Node = get_node("/root/DayNight")
@onready var _sessions: Node = $"../../PlayerSessions"
@onready var _upgrades: ProductionUpgrades = $"../ProductionUpgrades"
@onready var _capture: TowerCapture = $"../TowerCapture"
@onready var _siege: Node = get_node_or_null("../SiegeWindows")
@onready var _bombs: BombThrows = $"../BombThrows"


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not multiplayer.has_multiplayer_peer():
		return
	advance_channels()
	_check_left -= delta
	if _check_left <= 0.0:
		_check_left = CHECK_SECONDS
		observe_walks_and_holdings()
		for peer: int in _viewers.keys():
			if peer == multiplayer.get_unique_id() or peer in multiplayer.get_peers():
				_publish(peer)
			else:
				_viewers.erase(peer)
				_notices.erase(peer)
				_sent.erase(peer)


func observe_walks_and_holdings() -> void:
	if not multiplayer.is_server():
		return
	var held := {}
	var gates := {}
	var structures: Dictionary = _map.placed_structures()
	for id in structures:
		var entry: Dictionary = structures[id]
		if entry["name"] != CASTLE:
			continue
		var anchor: Vector2i = entry["anchor"]
		gates[anchor] = _map.to_global(_map.map_to_local(anchor))
		if entry["owner"] > 0 and entry.get("hp", 0) > 0:
			held[anchor] = true
			_state.observe(
				anchor,
				_sessions.kingdom_owner.call(entry["owner"]),
				_under_siege(id, entry),
				_now()
			)
	_state.forget_unheld(held)
	var previous := _last_position
	_last_position = {}
	for body in get_parent().get_children():
		if (
			not body is CharacterBody2D
			or not str(body.name).is_valid_int()
			or Interaction.player_dead(body)
		):
			continue
		var peer := int(str(body.name))
		var pos: Vector2 = body.global_position
		_last_position[peer] = pos
		var old: Vector2 = previous.get(peer, pos)
		var walk := old.distance_to(pos)
		if walk <= 0.0 or walk > MAX_WALK_STEP:
			continue
		for anchor: Vector2i in gates:
			var gate: Vector2 = gates[anchor]
			if old.distance_to(gate) > VISIT_RADIUS and pos.distance_to(gate) <= VISIT_RADIUS:
				_state.visit(anchor, _sessions.kingdom_owner.call(peer))


func inspect(origin: int) -> void:
	if _inspect_id == origin:
		return
	_inspect_id = origin
	_offer = {}
	if multiplayer.is_server():
		_inspect(multiplayer.get_unique_id(), origin)
	else:
		_request_inspect.rpc_id(1, origin)


func offer() -> Dictionary:
	return _offer


@rpc("any_peer", "reliable", "call_remote")
func _request_inspect(origin: int) -> void:
	if multiplayer.is_server():
		_inspect(multiplayer.get_remote_sender_id(), origin)


func _inspect(peer: int, origin: int) -> void:
	_sent.erase(peer)
	if origin <= 0 or _upgrades.placement(origin).get("owner") != peer:
		_viewers.erase(peer)
		return
	_viewers[peer] = origin
	_notices.erase(peer)
	_publish(peer)


func begin(origin: int, destination: int) -> void:
	if multiplayer.is_server():
		host_begin(multiplayer.get_unique_id(), origin, destination)
	else:
		_request_begin.rpc_id(1, origin, destination)


@rpc("any_peer", "reliable", "call_remote")
func _request_begin(origin: int, destination: int) -> void:
	host_begin(multiplayer.get_remote_sender_id(), origin, destination)


func host_begin(peer: int, origin: int, destination: int) -> bool:
	if not multiplayer.is_server() or _channels.has(peer):
		return false
	var body := _hero(peer)
	var reason := _refusal(peer, origin, destination, body)
	if not reason.is_empty():
		_notices[peer] = reason
		_publish(peer)
		return false
	_channels[peer] = Channel.new(
		origin, destination, body.global_position, _now() + CastleTravelState.CHANNEL_SECONDS
	)
	_notices.erase(peer)
	_publish(peer)
	return true


func advance_channels() -> void:
	if not multiplayer.is_server():
		return
	var now := _now()
	for peer: int in _channels.keys():
		var channel := _channels[peer]
		var body := _hero(peer)
		var reason := _refusal(peer, channel.from_id, channel.to_id, body)
		if body != null and body.global_position.distance_to(channel.started_at) > MOVE_THRESHOLD:
			reason = "Movement interrupted the warp"
		if reason.is_empty() and now < channel.ends:
			continue
		_channels.erase(peer)
		if reason.is_empty():
			var landing := _landing(_upgrades.placement(channel.to_id))
			if landing.is_finite():
				_perform(peer, landing)
				_state.start_cooldown(_sessions.kingdom_owner.call(peer), now)
			else:
				reason = "Destination gate is blocked"
		if reason.is_empty():
			_notices.erase(peer)
		else:
			_notices[peer] = reason
		_publish(peer)


func _refusal(peer: int, origin: int, destination: int, body: CharacterBody2D) -> String:
	var source := _upgrades.placement(origin)
	var target := _upgrades.placement(destination)
	var reach_reason := _check_endpoints(peer, source, target, body)
	if not reach_reason.is_empty():
		return reach_reason
	if _under_siege(origin, source) or _under_siege(destination, target):
		return "Warp is unavailable during a siege"
	var access := _state.refusal(target["anchor"], _sessions.kingdom_owner.call(peer), _now())
	if not access.is_empty():
		return access
	var cooldown := _state.cooldown(_sessions.kingdom_owner.call(peer), _now())
	if cooldown > 0.0:
		return "Warp cooldown · %d s" % ceili(cooldown)
	if _in_combat(body, peer):
		return "Combat interrupted the warp"
	return ""


func _check_endpoints(
	peer: int, source: Dictionary, target: Dictionary, body: CharacterBody2D
) -> String:
	if source.get("name") != CASTLE or target.get("name") != CASTLE or target["id"] == source["id"]:
		return "Choose another castle"
	if source.get("owner") != peer or target.get("owner") != peer:
		return "You must own both castles"
	if body == null or Interaction.player_dead(body) or not _at_castle(body, source):
		return "Stand at the origin castle"
	if not _level_ready(source) or not _level_ready(target):
		return "Both castles require Lv %d" % CastleTravelState.MIN_LEVEL
	return ""


func _at_castle(body: CharacterBody2D, source: Dictionary) -> bool:
	var at := body.global_position
	var gate := _map.to_global(_map.map_to_local(source["anchor"]))
	var cell := _map.local_to_map(_map.to_local(at))
	return (
		at.distance_to(gate) <= VISIT_RADIUS
		or _map.structure_placement_at(cell).get("id") == source["id"]
	)


func _in_combat(body: CharacterBody2D, peer: int) -> bool:
	var health: PlayerHealth = body.get_node_or_null("Health")
	return (
		(body.has_method("sword_active") and body.sword_active())
		or (health != null and health.is_invulnerable())
		or (_bombs != null and not _bombs.is_ready(peer))
	)


func _under_siege(id: int, entry: Dictionary) -> bool:
	if (_siege != null and _siege.is_active(entry["anchor"])) or _capture.progress.has(id):
		return true
	var centre := _map.to_global(_map.map_to_local(entry["anchor"]))
	return _capture.sides_near(centre).keys().any(
		func(side: int) -> bool: return side != entry["owner"]
	)


static func _level_ready(entry: Dictionary) -> bool:
	return (
		int(entry.get("upgrade_level", 0)) + 1 >= CastleTravelState.MIN_LEVEL
		and entry.get("hp", 0) > 0
	)


func _landing(target: Dictionary) -> Vector2:
	var turn := int(target.get("rotation", 0))
	var outside := Vector2(StartCastle.GATE_FRONT).rotated(turn * PI / 2.0).round()
	var cell: Vector2i = target["anchor"] + Vector2i(outside)
	if (
		not WorldCellQueries.on_land(_map, cell)
		or _map.has_wall(cell)
		or not _map.predicted_clear(cell)
	):
		return Vector2.INF
	if not _map.structure_placement_at(cell).is_empty():
		return Vector2.INF
	return _map.to_global(_map.map_to_local(cell))


func _perform(peer: int, landing: Vector2) -> void:
	_warp_sequence += 1
	_last_position.erase(peer)
	_receive_warp(peer, landing, _warp_sequence)
	if not multiplayer.get_peers().is_empty():
		_receive_warp.rpc(peer, landing, _warp_sequence)


@rpc("authority", "reliable", "call_remote")
func _receive_warp(peer: int, landing: Vector2, version: int) -> void:
	var body := _hero(peer)
	if body != null and body.has_method("apply_castle_warp"):
		body.apply_castle_warp(body.get_parent().to_local(landing), version)


func _publish(peer: int) -> void:
	if not _viewers.has(peer):
		return
	var origin := _viewers[peer]
	var options := []
	var body := _hero(peer)
	var entries: Dictionary = _map.placed_structures()
	for id in entries:
		var entry: Dictionary = entries[id]
		if id != origin and entry["name"] == CASTLE and entry["owner"] == peer:
			var anchor: Vector2i = entry["anchor"]
			options.append([id, "%d, %d" % [anchor.x, anchor.y], _refusal(peer, origin, id, body)])
	var channel: Channel = _channels.get(peer)
	var seconds := 0 if channel == null else ceili(maxf(0.0, channel.ends - _now()))
	var report := {
		"origin": origin, "options": options, "seconds": seconds, "notice": _notices.get(peer, "")
	}
	if report == _sent.get(peer):
		return
	_sent[peer] = report
	if peer == multiplayer.get_unique_id():
		_receive_offer(report)
	elif peer in multiplayer.get_peers():
		_receive_offer.rpc_id(peer, report)


@rpc("authority", "reliable", "call_remote")
func _receive_offer(report: Dictionary) -> void:
	if report["origin"] == _inspect_id:
		_offer = report


func _hero(peer: int) -> CharacterBody2D:
	return get_node_or_null("../%d" % peer) as CharacterBody2D


func _now() -> float:
	return _clock.match_seconds


func save_state() -> Dictionary:
	return _state.save_state(_now())


func restore_state(data: Dictionary) -> void:
	_state.restore_state(data)
	_channels.clear()
	_last_position.clear()
