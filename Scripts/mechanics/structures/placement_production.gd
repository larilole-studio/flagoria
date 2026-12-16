extends RefCounted
## Advances each registered placement on the host's world clock.

const PHASE_SYNC_INTERVAL := 1.0

var _map: TileMap
var _cycle_key: StringName
var _output_key: StringName
var _resource: StringName
var _peer_grant_rpc: StringName
var _elapsed: Dictionary[int, float] = {}
var _phase_sync_remaining := PHASE_SYNC_INTERVAL


func _init(
	map: TileMap,
	cycle_key: StringName,
	output_key: StringName,
	resource: StringName,
	peer_grant_rpc: StringName
) -> void:
	_map = map
	_cycle_key = cycle_key
	_output_key = output_key
	_resource = resource
	_peer_grant_rpc = peer_grant_rpc


func _register_placement(id: int) -> void:
	_elapsed[id] = 0.0


func _remove_placement(id: int) -> void:
	_elapsed.erase(id)


func clear() -> void:
	_elapsed.clear()
	_phase_sync_remaining = PHASE_SYNC_INTERVAL


func elapsed(id: int) -> float:
	return _elapsed.get(id, 0.0)


func restore_elapsed(id: int, saved: Variant) -> void:
	# A fresh placement already starts at zero, including legacy saves.
	if _elapsed.has(id) and (saved is int or saved is float):
		var seconds := float(saved)
		if seconds >= 0.0 and is_finite(seconds):
			# Keep the phase when opening a save made with a longer cycle.
			_elapsed[id] = fmod(seconds, Tuning.value(_cycle_key))


func is_producing(id: int) -> bool:
	## Replicas use owner connectivity to show whether a placement can deliver.
	return _elapsed.has(id) and _owner_connected(_map._structures.owner_of(id))


func advance(seconds: float) -> void:
	## Consume undeliverable cycles and keep the fractional remainder.
	if _elapsed.is_empty() or seconds <= 0.0 or not _map.is_inside_tree():
		return
	var api := _map.multiplayer
	if not api.has_multiplayer_peer() or not api.is_server():
		return
	var cycle := Tuning.value(_cycle_key)
	var amount_per_cycle := int(Tuning.value(_output_key))
	var completed_cycle := false
	for id in _elapsed:
		var total := _elapsed[id] + seconds
		if total < cycle:
			_elapsed[id] = total
			continue
		var entry: Dictionary = _map._structures.placement_details(id)
		var level := int(entry.get("upgrade_level", 0)) + 1
		var amount := floori(total / cycle) * amount_per_cycle * level
		_elapsed[id] = fmod(total, cycle)
		_deliver(_map._structures.owner_of(id), amount)
		completed_cycle = true
	_phase_sync_remaining -= seconds
	if completed_cycle or _phase_sync_remaining <= 0.0:
		sync_phases()
		_phase_sync_remaining = PHASE_SYNC_INTERVAL


func sync_phases(peer_id := 0) -> void:
	## Replicate host samples periodically, at payout, and after a join's placement list.
	var api := _map.multiplayer
	if _elapsed.is_empty() or not api.is_server() or api.get_peers().is_empty():
		return
	var requests := _map.get_node_or_null("../StructureRequests") as StructureRequests
	if requests != null:
		requests.rpc_id(peer_id, &"_apply_production_phases", _resource, _elapsed)


func apply_phases(phases: Dictionary) -> void:
	## Replica phases are read-only samples. Only advance() can grant output.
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
	if not _owner_connected(owner):
		return
	var requests := _map.get_node_or_null("../StructureRequests") as StructureRequests
	if requests == null:
		return
	if owner == _map.multiplayer.get_unique_id():
		if requests.inventory != null:
			requests.inventory.add(_resource, amount)
	else:
		if requests.inventory != null:
			var credit := (
				Vector2i(amount, 0) if _resource == Inventory.WOOD else Vector2i(0, amount)
			)
			requests.inventory.record_peer_credit(owner, credit)
		requests.rpc_id(owner, _peer_grant_rpc, amount)
