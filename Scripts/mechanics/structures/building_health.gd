class_name BuildingHealth
extends Node2D
## Host combat API for named placements. HP travels with placement snapshots
## and saves. Live damage arrives on the same reliable channel as removal.

signal building_damaged(placement_id: int, owner: int, hp: int)
signal building_damage_recorded(placement: Dictionary, amount: int)
signal building_zeroed(placement_id: int)
signal owner_alert(id: int, cell: Vector2i, building: String)

const WorldMap := preload("res://Scripts/world/TileMap.gd")

@onready var _map: WorldMap = $"../worldMap"
@onready var _requests: StructureRequests = $"../StructureRequests"
@onready var _sieges: SiegeWindows = get_node_or_null("../SiegeWindows")


func hp(placement_id: int) -> int:
	var entry := _map._structures.placement_details(placement_id)
	return _remaining_hp(entry)


func max_hp(placement_id: int) -> int:
	var entry := _map._structures.placement_details(placement_id)
	return 0 if entry.is_empty() else _maximum(entry)


func damage_display_entries() -> Array[Dictionary]:
	## Detached snapshots of damaged placements in drawn chunks.
	var entries: Array[Dictionary] = []
	var placements := _map.placed_structures()
	for id: int in placements:
		var placement: Dictionary = placements[id]
		if not placement.has("hp") or not _map.is_drawn(placement["anchor"]):
			continue
		var entry := _map._structures.placement_details(id)
		var fraction := float(_remaining_hp(entry)) / _maximum(entry)
		if fraction < 1.0:
			entry["fraction"] = fraction
			entry.make_read_only()
			entries.append(entry)
	return entries


func placement_at(world_position: Vector2) -> int:
	return _map._structures.placement_at(_map.local_to_map(_map.to_local(world_position)))


func nearest_in_arc(origin: Vector2, angle: float, reach: float, arc: float) -> int:
	var radius := Vector2.ONE * reach
	var first := _map.local_to_map(_map.to_local(origin - radius))
	var last := _map.local_to_map(_map.to_local(origin + radius))
	var best := 0
	var best_distance := reach
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var id := _map._structures.placement_at(cell)
			if id == 0:
				continue
			var offset := _map.to_global(_map.map_to_local(cell)) - origin
			var distance := offset.length()
			if (
				distance > 0.001
				and distance <= best_distance
				and absf(angle_difference(angle, offset.angle())) <= arc * 0.5
			):
				best = id
				best_distance = distance
	return best


func is_hostile(placement_id: int, attacker_side: int) -> bool:
	var entry := _map._structures.placement_details(placement_id)
	var owner: int = entry.get("owner", StructurePlacer.OWNER_NEUTRAL)
	return (
		owner != attacker_side
		and owner != StructurePlacer.OWNER_NEUTRAL
		and _remaining_hp(entry) > 0
	)


func nearest_enemy(origin: Vector2, reach: float, attacker_side: int) -> Dictionary:
	var radius := Vector2.ONE * reach
	var first := _map.local_to_map(_map.to_local(origin - radius))
	var last := _map.local_to_map(_map.to_local(origin + radius))
	var best := {}
	var best_distance := reach * reach
	var eligible := {}
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var id := _map._structures.placement_at(cell)
			if id == 0:
				continue
			if not eligible.has(id):
				eligible[id] = is_hostile(id, attacker_side)
			if not eligible[id]:
				continue
			var at := _map.to_global(_map.map_to_local(cell))
			var distance := origin.distance_squared_to(at)
			if distance <= best_distance:
				best_distance = distance
				best = {"id": id, "position": at}
	return best


func host_damage(placement_id: int, amount: int, attacker_side: int) -> bool:
	if not multiplayer.is_server() or amount <= 0:
		return false
	var entry := _map._structures.placement_details(placement_id)
	var before := _remaining_hp(entry)
	if before <= 0 or entry["owner"] == attacker_side:
		return false
	if _sieges != null:
		if _sieges.home_protected(entry):
			return false
		if attacker_side == StructurePlacer.OWNER_MOBS and not SiegeWindows.is_home(entry):
			amount = _sieges.perimeter_damage(entry["owner"], entry["anchor"], amount, before)
			if amount <= 0:
				return false
		_sieges.declare_on_attack(entry, attacker_side)
	var remaining := maxi(0, before - amount)
	if not multiplayer.get_peers().is_empty():
		receive_damage.rpc(placement_id, remaining)
	_publish_owner_alert(placement_id, entry)
	_apply_damage(placement_id, remaining, entry["owner"])
	building_damage_recorded.emit(entry, before - remaining)
	if remaining == 0 and _map.remove_structure(placement_id):
		_requests.publish_structure_removed(placement_id)
	return true


func host_raid_wall_damage(cell: Vector2i) -> bool:
	if not multiplayer.is_server() or not _map.has_wall(cell):
		return false
	var wall := _map.wall_state(cell)
	var amount := 1
	if _sieges != null:
		amount = _sieges.perimeter_damage(wall["owner"], cell, 1, _map.wall_hp(cell))
	return amount > 0 and _requests.host_damage_wall(cell, amount)


@rpc("authority", "call_remote", "reliable")
func receive_damage(placement_id: int, remaining: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	var entry := _map._structures.placement_details(placement_id)
	if not entry.is_empty():
		_apply_damage(placement_id, remaining, entry["owner"])


func _publish_owner_alert(id: int, placement: Dictionary) -> void:
	var owner: int = placement["owner"]
	if owner < 1:
		return
	var anchor: Vector2i = placement["anchor"]
	var kind: String = placement["name"]
	if owner == multiplayer.get_unique_id():
		owner_alert.emit(id, anchor, kind)
	elif owner in multiplayer.get_peers():
		_receive_owner_alert.rpc_id(owner, id, anchor, kind)


@rpc("authority", "call_remote", "reliable")
func _receive_owner_alert(id: int, cell: Vector2i, building: String) -> void:
	owner_alert.emit(id, cell, building)


func _apply_damage(placement_id: int, remaining: int, owner: int) -> void:
	_map._structures.set_building_hp(placement_id, remaining)
	building_damaged.emit(placement_id, owner, remaining)
	if remaining == 0:
		building_zeroed.emit(placement_id)


func _remaining_hp(entry: Dictionary) -> int:
	if entry.is_empty():
		return 0
	var maximum := _maximum(entry)
	return clampi(entry.get("hp", maximum), 0, maximum)


func _maximum(entry: Dictionary) -> int:
	var kind: String = entry["name"]
	var level: int = entry.get("upgrade_level", 0)
	if kind == "castle":
		return Tuning.building_max_hp(kind) + level * BuildingLevels.CASTLE_HP_PER_UPGRADE
	return Tuning.building_max_hp(kind) + DefenseStats.health_bonus(kind, level)
