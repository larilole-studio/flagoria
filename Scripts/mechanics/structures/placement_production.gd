extends RefCounted

const PHASE_SYNC_INTERVAL := 1.0

var _map: TileMap
var _kind: String
var _resource: StringName
var _elapsed: Dictionary[int, float] = {}
var _phase_sync_remaining := PHASE_SYNC_INTERVAL
var _cadence: Dictionary = {}


func _init(map: TileMap, kind: String, resource: StringName) -> void:
	_map = map
	_kind = kind
	_resource = resource


func _register_placement(id: int) -> void:
	_elapsed[id] = 0.0
	_cadence.clear()


func _remove_placement(id: int) -> void:
	_elapsed.erase(id)
	_cadence.clear()


func structure_kind() -> String:
	return _kind


func clear() -> void:
	_elapsed.clear()
	_cadence.clear()
	_phase_sync_remaining = PHASE_SYNC_INTERVAL


func output_factor(id: int) -> float:
	return _cadence.get(id, 1.0)


func elapsed(id: int) -> float:
	return _elapsed.get(id, 0.0)


func restore_elapsed(id: int, saved: Variant) -> void:
	if _elapsed.has(id) and (saved is int or saved is float):
		var seconds := float(saved)
		if seconds >= 0.0 and is_finite(seconds):
			_elapsed[id] = fmod(seconds, BuildingLevels.cycle_seconds(_kind))


func is_producing(id: int) -> bool:
	return _elapsed.has(id) and _owner_connected(_map._structures.owner_of(id))


func advance(seconds: float) -> void:
	if _elapsed.is_empty() or seconds <= 0.0 or not _map.is_inside_tree():
		return
	var api := _map.multiplayer
	if not api.has_multiplayer_peer() or not api.is_server():
		return
	if _cadence.is_empty() or seconds >= _phase_sync_remaining:
		_cadence = ProducerSlots.cadence_factors(_map.placed_structures(), _kind)
	var cycle := BuildingLevels.cycle_seconds(_kind)
	var completed_cycle := false
	for id in _elapsed:
		var total := _elapsed[id] + seconds * output_factor(id)
		if total < cycle:
			_elapsed[id] = total
			continue
		var entry: Dictionary = _map._structures.placement_details(id)
		var upgrade := int(entry.get("upgrade_level", 0))
		var amount := floori(total / cycle) * BuildingLevels.per_cycle(_kind, upgrade)
		_elapsed[id] = fmod(total, cycle)
		_deliver(_map._structures.owner_of(id), amount)
		completed_cycle = true
	_phase_sync_remaining -= seconds
	if completed_cycle or _phase_sync_remaining <= 0.0:
		sync_phases()
		_phase_sync_remaining = PHASE_SYNC_INTERVAL


func sync_phases(peer_id := 0) -> void:
	var api := _map.multiplayer
	if _elapsed.is_empty() or not api.is_server() or api.get_peers().is_empty():
		return
	var requests := _map.get_node_or_null("../StructureRequests") as StructureRequests
	if requests != null:
		requests.rpc_id(peer_id, &"_apply_production_phases", _resource, _elapsed, _cadence)


func apply_phases(phases: Dictionary, cadence: Dictionary) -> void:
	_cadence = cadence
	for id in phases:
		if _elapsed.has(id):
			_elapsed[id] = phases[id]


func _owner_connected(owner: int) -> bool:
	if owner <= 0 or not _map.is_inside_tree():
		return false
	var api := _map.multiplayer
	var peer := api.multiplayer_peer
	return (
		peer != null
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
		and (owner == api.get_unique_id() or owner in api.get_peers())
	)


func _deliver(owner: int, amount: int) -> void:
	var upgrades := _map.get_node_or_null("../ProductionUpgrades") as ProductionUpgrades
	if upgrades != null:
		var output := Vector2i(amount, 0) if _resource == Inventory.WOOD else Vector2i(0, amount)
		upgrades.accrue_production(owner, output)
