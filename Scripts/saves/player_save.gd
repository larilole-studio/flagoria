class_name PlayerSave
extends RefCounted
## The player section of a world save (#197): where this peer is, their
## health, wood, stone, score, charted ground and the chunks that already paid
## discovery points and the castle sites that already paid this player.
##
## An empty section, or a section a file does not have, is the default
## player: the map's spawn, full health, no resources, no score, nothing charted.
## A bad value on one key falls back to that default and the rest still load.
## docs/world-saves.md describes the keys. The container (MapSave) stores the
## object as it was written.


static func capture(game: Node) -> Dictionary:
	## The player section for the world `game` is playing.
	var body := _body(game)
	var who := _who(body)
	var out := {
		"wood": _resource_count(game, Inventory.WOOD),
		"stone": _resource_count(game, Inventory.STONE),
	}
	out.merge(capture_points(game, who))
	out.merge(capture_map(game))
	if body is Node2D:
		out.merge(capture_position_and_gear(body))
		var health := body.get_node_or_null("Health") as PlayerHealth
		if health != null:
			out["health"] = health.health
	return out


static func capture_peer(game: Node, peer_id: int, body: Node2D, chart: Variant) -> Dictionary:
	var balance: Vector2i = game.get_node("Inventory").peer_balance(peer_id)
	var record := {
		"wood": balance.x,
		"stone": balance.y,
		"charted": encode_chart(chart),
		"away": {"holdings": AwaySummary.holdings_of(body.get_parent(), peer_id)}
	}
	record.merge(capture_position_and_gear(body))
	return record.merged(capture_points(game, peer_id))


static func capture_position_and_gear(body: Node2D) -> Dictionary:
	var data := {"position": [body.position.x, body.position.y]}
	var health := body.get_node_or_null("Health") as PlayerHealth
	if health != null:
		data["armour"] = health.armour
		data["bombs"] = health.bombs
	return data


static func capture_map(game: Node) -> Dictionary:
	return {"charted": encode_chart(_chart(game)), "discovered": _found(game)}


static func position_of(data: Dictionary, world: TileMap = null) -> Variant:
	## The saved world position, or null when the section does not name one
	## (the player then uses the map's spawn).
	var raw = data.get("position", null)
	if not raw is Array or raw.size() != 2 or not _is_number(raw[0]) or not _is_number(raw[1]):
		return null
	var at := Vector2(float(raw[0]), float(raw[1]))
	if not at.is_finite():
		return null
	return StartCastle.clear_saved_position(world, at) if world != null else at


static func balance_of(data: Dictionary) -> Vector2i:
	return Vector2i(
		clampi(_whole(data.get("wood", 0), 0), 0, 2147483647),
		clampi(_whole(data.get("stone", 0), 0), 0, 2147483647)
	)


static func apply(game: Node, body: Node, data: Dictionary) -> void:
	## Puts `data` onto `body` and the scene-level resources, score, chart and
	## discovery set. Missing and bad keys become the default player.
	var who := _who(body)
	_apply_chart(game, data.get("charted", {}))
	_apply_resource(game, Inventory.WOOD, data.get("wood", 0))
	_apply_resource(game, Inventory.STONE, data.get("stone", 0))
	apply_points(game, who, data)
	_apply_found(game, data.get("discovered", {}))
	if body is Node2D:
		var map := game.get_node_or_null("World/worldMap") as TileMap
		var at: Variant = position_of(data, map)
		if (
			at is Vector2
			and (
				map == null
				or WorldCellQueries.position_on_land(map, map.get_parent().to_global(at))
			)
		):
			body.position = at
			body.reset_physics_interpolation()
		var health := body.get_node_or_null("Health")
		if health is PlayerHealth:
			health.set_health_now(_health_of(data.get("health", null), health.max_health))
			restore_gear(health, data)


static func restore_gear(health: PlayerHealth, data: Dictionary) -> void:
	var value := _whole(data.get("armour", 0), 0)
	health.restore_armour(value if value >= 0 and value <= PlayerHealth.MAX_ARMOUR else 0)
	health.set_bombs(_whole(data.get("bombs"), PlayerHealth.START_BOMBS))


static func _body(game: Node) -> Node:
	var world := game.get_node_or_null("World")
	if world == null:
		return null
	var id := "1"
	if game.multiplayer:
		id = str(game.multiplayer.get_unique_id())
	var body := world.get_node_or_null(id)
	return body if body is Node2D else null


static func _who(body: Node) -> int:
	if body and str(body.name).is_valid_int():
		return int(str(body.name))
	return 1


static func _chart(game: Node) -> ExploredMap:
	var sessions := game.get_node_or_null("PlayerSessions")
	return sessions.local_chart if sessions != null else null


static func encode_chart(chart: ExploredMap) -> Dictionary:
	var out := {}
	if chart == null:
		return out
	for chunk in chart.chunks():
		var bits := chart.chunk_bits(chunk)
		if bits.size() != ExploredMap.CHUNK_BYTES:
			continue
		# The key is the chunk index, the same "cx,cy" the chart uses.
		out[WorldSave.cell_key(chunk)] = Marshalls.raw_to_base64(bits)
	return out


static func decode_chart(data) -> Dictionary:
	## chunk (Vector2i) -> bitset. A bad chunk is dropped.
	var out := {}
	if not data is Dictionary:
		return out
	for key in data:
		var chunk: Variant = WorldSave.parse_cell(str(key))
		if chunk == null or not data[key] is String:
			continue
		var bits := Marshalls.base64_to_raw(data[key])
		if bits.size() != ExploredMap.CHUNK_BYTES:
			continue
		out[chunk] = bits
	return out


static func _apply_chart(game: Node, data) -> void:
	var sessions := game.get_node_or_null("PlayerSessions")
	if sessions != null:
		sessions.restore_local_chart(decode_chart(data))


static func _resource_count(game: Node, resource: StringName) -> int:
	var inventory := game.get_node_or_null("Inventory") as Inventory
	return inventory.count_of(resource) if inventory else 0


static func _apply_resource(game: Node, resource: StringName, value: Variant) -> void:
	var inventory := game.get_node_or_null("Inventory") as Inventory
	if inventory == null:
		return
	var want := maxi(_whole(value, 0), 0)
	var have := inventory.count_of(resource)
	if want > have:
		inventory.add(resource, want - have)
	elif have > want:
		inventory.spend(resource, have - want)


static func capture_points(game: Node, who: int) -> Dictionary:
	## Land is derived from the city and applied again on load.
	var points := game.get_node_or_null("Points") as Points
	if points == null:
		return {"score": 0}
	return {"score": points.earned_of(who), "conquest_sites": points.conquest_sites(who)}


static func apply_points(game: Node, who: int, data: Dictionary) -> void:
	var points := game.get_node_or_null("Points") as Points
	if points != null:
		points.restore_conquests(who, data.get("conquest_sites"))
		points.restore_total(who, maxi(_whole(data.get("score", 0), 0), 0))


static func _found(game: Node) -> Dictionary:
	var discovery := game.get_node_or_null("Discovery")
	return discovery.save_found() if discovery and discovery.has_method("save_found") else {}


static func _apply_found(game: Node, data) -> void:
	var discovery := game.get_node_or_null("Discovery")
	if discovery and discovery.has_method("restore_found"):
		discovery.restore_found(data if data is Dictionary else {})


static func _health_of(value, max_health: int) -> int:
	var n := _whole(value, -1)
	if n < 0 or n > max_health:
		return max_health
	return n


static func _whole(value, fallback: int) -> int:
	## JSON reads numbers as floats. A whole number of either type counts;
	## anything else uses `fallback`.
	if _is_number(value) and float(value) == floorf(float(value)):
		return int(value)
	return fallback


static func _is_number(value) -> bool:
	return value is int or value is float
