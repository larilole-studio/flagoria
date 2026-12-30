class_name RuinCampaign
extends Node

signal report_changed

const CHECKPOINTS := 3
const DAY_SECONDS := 600.0

var _ruins: Dictionary[Vector2i, bool] = {}
var _scores: Dictionary[int, int] = {}
var _checkpoint := 0
var _next := 0.0
var _local_report: Array[int] = [-1, 0]

@onready var _map: TileMap = $"../worldMap"
@onready var _cities: Cities = $"../Cities"
@onready var _sessions: Node = $"../../PlayerSessions"
@onready var _clock: Node = get_node("/root/DayNight")


func _ready() -> void:
	multiplayer.peer_connected.connect(sync_to_peer.call_deferred)


func record_ruin(anchor: Vector2i) -> void:
	if not multiplayer.is_server():
		return
	_ruins[anchor] = true
	if _next <= 0.0 and _checkpoint == 0:
		_next = (floorf(_clock.match_seconds / DAY_SECONDS) + 1.0) * DAY_SECONDS
		_publish()


func _process(_delta: float) -> void:
	advance(_clock.match_seconds)


func advance(now: float) -> void:
	if not multiplayer.is_server() or _next <= 0.0 or now < _next or _checkpoint >= CHECKPOINTS:
		return
	var holding_ruin := {}
	var holding_city := {}
	for anchor: Vector2i in _ruins:
		var entry: Dictionary = _map.structure_placement_at(anchor)
		if (
			entry.get("anchor") != anchor
			or entry.get("name") not in [BuildCosts.CASTLE, BuildCosts.CASTLE_FOUNDATION]
		):
			continue
		var owner := int(entry.get("owner", 0))
		if owner > 0:
			holding_ruin[_sessions.kingdom_owner.call(owner)] = true
	var placements: Dictionary = _map.placed_structures()
	for id in _cities.cities:
		var entry: Dictionary = placements.get(id, {})
		var owner := int(entry.get("owner", 0))
		if owner > 0 and not _ruins.has(entry.get("anchor", Vector2i.MAX)):
			holding_city[_sessions.kingdom_owner.call(owner)] = true
	while now >= _next and _checkpoint < CHECKPOINTS:
		for owner: int in holding_ruin:
			if holding_city.has(owner):
				_scores[owner] = _scores.get(owner, 0) + 1
		_checkpoint += 1
		_next += DAY_SECONDS
	_publish()


func report() -> Array[int]:
	return _report_for(multiplayer.get_unique_id()) if multiplayer.is_server() else _local_report


func _report_for(peer: int) -> Array[int]:
	if _next <= 0.0 or _sessions == null:
		return [-1, 0]
	return [_checkpoint, _scores.get(_sessions.kingdom_owner.call(peer), 0)]


func _publish() -> void:
	report_changed.emit()
	for peer in multiplayer.get_peers():
		sync_to_peer(peer)


func sync_to_peer(peer: int) -> void:
	if multiplayer.is_server() and peer in multiplayer.get_peers():
		_receive_report.rpc_id(peer, _report_for(peer))


@rpc("authority", "reliable", "call_remote")
func _receive_report(value: Array[int]) -> void:
	_local_report = value
	report_changed.emit()


func save_state() -> Dictionary:
	if _next <= 0.0:
		return {}
	var scores := {}
	for owner: int in _scores:
		scores[str(owner)] = _scores[owner]
	return {
		"ruins": _ruins.keys().map(WorldSave.cell_key),
		"checkpoint": _checkpoint,
		"next": _next,
		"scores": scores,
	}


func restore_state(state: Dictionary) -> void:
	_ruins.clear()
	_scores.clear()
	var ruins: Variant = state.get("ruins", [])
	if ruins is Array:
		for key: Variant in ruins:
			var anchor: Variant = WorldSave.parse_cell(key) if key is String else null
			if anchor != null:
				_ruins[anchor] = true
	var scores: Variant = state.get("scores", {})
	if scores is Dictionary:
		for key: Variant in scores:
			var count: Variant = scores[key]
			if key is String and key.is_valid_int() and (count is int or count is float):
				_scores[int(key)] = clampi(int(count), 0, CHECKPOINTS)
	var checkpoint: Variant = state.get("checkpoint", 0)
	_checkpoint = (
		clampi(int(checkpoint), 0, CHECKPOINTS) if checkpoint is int or checkpoint is float else 0
	)
	var next: Variant = state.get("next", 0.0)
	_next = maxf(0.0, float(next)) if (next is float or next is int) and is_finite(next) else 0.0
	report_changed.emit()
