class_name WorldCellQueries
extends RefCounted
## Checks terrain collision, occupancy and spawn cells on the map.

## Keep world-to-cell conversion in range even for untrusted position packets.
const POSITION_LIMIT := 1 << 24
const LAND_SEARCH_RADIUS := 24


static func in_world(map, cell: Vector2i) -> bool:
	var extent: int = map.archipelago_world_extent
	return (
		map.archipelago_spacing <= 0
		or extent <= 0
		or (absi(cell.x) <= extent and absi(cell.y) <= extent)
	)


static func is_standable(map, cell: Vector2i) -> bool:
	## Predicted ground also works outside the painted window. Built planks
	## supply walkable ground, so crossing bridges is legal.
	if not in_world(map, cell):
		return false
	if map.is_drawn(cell):
		return map.is_walkable_land(cell)
	return map.ground_is_walkable(map.predict_cell(cell)[0])


static func is_buildable(map, cell: Vector2i, plank := false) -> bool:
	## Structures, generated buildings and walls need land under every cell.
	## Planks alone take water within the world; their caller checks support.
	if not in_world(map, cell) or map.has_bridge(cell):
		return false
	if plank:
		return map.predict_cell(cell)[0] == TileCatalog.WATER
	return map.ground_is_walkable(map.predict_cell(cell)[0])


static func is_buildable_area(map, area: Rect2i) -> bool:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if not is_buildable(map, Vector2i(x, y)):
				return false
	return true


static func valid_position(map, at: Vector2) -> bool:
	## Position is in the map's local coordinates.
	return (
		at.is_finite()
		and maxf(absf(at.x), absf(at.y)) <= POSITION_LIMIT
		and is_standable(map, map.local_to_map(at))
	)


static func nearest_land(map, origin: Vector2i) -> Variant:
	## Bounded Manhattan rings, with ties ordered by row then column.
	for radius in range(LAND_SEARCH_RADIUS + 1):
		for y in range(-radius, radius + 1):
			var x := radius - absi(y)
			var left := origin + Vector2i(-x, y)
			if is_buildable(map, left):
				return left
			var right := origin + Vector2i(x, y)
			if x != 0 and is_buildable(map, right):
				return right
	return null


static func player_spawn_position(map, taken: Array[Vector2], find_free: bool) -> Vector2:
	var cell := resolve_player_spawn(map)
	if not is_buildable(map, cell):
		var land: Variant = nearest_land(map, cell)
		if land == null:
			return Vector2.INF
		cell = land
	var spot: Vector2 = (
		map.free_spawn_position(cell, taken) if find_free else map.map_to_local(cell)
	)
	return spot if valid_position(map, spot) else Vector2.INF


static func player_on_cell(map, cell: Vector2i) -> bool:
	## True when a player's body box (a CharacterBody2D next to this map) overlaps the cell.
	var cell_rect := Rect2(
		map.to_global(map.map_to_local(cell) - Vector2(8, 8)), Vector2(16, 16) * map.global_scale
	)
	for node in map.get_parent().get_children():
		if not node is CharacterBody2D:
			continue
		var body := node.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if (
			body
			and body.shape
			and (body.global_transform * body.shape.get_rect()).intersects(cell_rect)
		):
			return true
	return false


static func mob_cells(map) -> Dictionary:
	## The cells under any mob's feet box (Mob.cells_under World/Mobs, next to
	## this map): a plant regrowing on one would trap that mob (#232).
	var world: Node = map.get_parent()
	var cells := Mob.cells_under(world.get_node_or_null("Mobs"))
	cells.merge(Mob.cells_under(world.get_node_or_null("Traders")))
	return cells


static func ground_is_walkable(map, atlas: Vector2i) -> bool:
	## True when the layer-0 tile at `atlas` has no collision.
	var src := map.tile_set.get_source(TileCatalog.SOURCE_ID) as TileSetAtlasSource
	var td := src.get_tile_data(atlas, 0) if src and src.has_tile(atlas) else null
	return td != null and td.get_collision_polygons_count(0) == 0


static func is_walkable_land(map, cell: Vector2i) -> bool:
	if map.get_cell_source_id(0, cell) == -1:
		return false
	var td = map.get_cell_tile_data(0, cell)
	if td == null:
		return false
	return td.get_collision_polygons_count(0) == 0


static func is_clear_ground(map, cell: Vector2i) -> bool:
	## Walkable ground with no tree, bush or stones on it; generates the cell's chunk first.
	if not map.is_drawn(cell):
		map.generate_chunk(map.map_to_local(cell))
	if not map.is_walkable_land(cell):
		return false
	if map.get_cell_source_id(1, cell) != -1:
		return false
	return map.get_cell_atlas_coords(map.GROUND_DECOR_LAYER, cell) != TileCatalog.STONES


static func resolve_player_spawn(
	map, origin_cell: Vector2i = Vector2i(0, 0), max_radius: int = 192
) -> Vector2i:
	## Gate front, else the first search. A later castle must not move it.
	if map._castle_front != null:
		return map._castle_front
	if not map.has_meta(&"resolved_spawn"):
		map.set_meta(
			&"resolved_spawn", SpawnFinder.resolve_player_spawn(map, origin_cell, max_radius)
		)
	return map.get_meta(&"resolved_spawn")
