class_name WorldCellQueries
extends RefCounted
## Checks terrain collision, occupancy and spawn cells on the map.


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


static func player_rects(map: TileMap) -> Array[Rect2]:
	## Body boxes of every player next to the map, once per can_place.
	var rects: Array[Rect2] = []
	var parent := map.get_parent()
	if parent == null:
		return rects
	for node in parent.get_children():
		if not node is CharacterBody2D:
			continue
		var body := node.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if body and body.shape:
			rects.append(body.global_transform * body.shape.get_rect())
	return rects


static func overlaps_player(map: TileMap, players: Array[Rect2], cell: Vector2i) -> bool:
	var cell_rect := Rect2(
		map.to_global(map.map_to_local(cell) - Vector2(8, 8)), Vector2(16, 16) * map.global_scale
	)
	for rect in players:
		if rect.intersects(cell_rect):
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


static func on_land(map, cell: Vector2i, bridges := false) -> bool:
	if map.has_bridge(cell):
		return bridges
	# Drawn ground includes authoritative claims that the terrain prediction omits.
	if map.is_drawn(cell):
		return is_walkable_land(map, cell)
	return ground_is_walkable(map, map.predict_cell(cell)[0])


static func area_on_land(map, origin: Vector2i, size: Vector2i) -> bool:
	for y in size.y:
		for x in size.x:
			if not on_land(map, origin + Vector2i(x, y)):
				return false
	return true


static func position_on_land(map, at: Vector2, bridges := true) -> bool:
	return at.is_finite() and on_land(map, map.local_to_map(map.to_local(at)), bridges)


static func hero_position_traversable(at: Vector2, map, peer_id: int, feet_offset: Vector2) -> bool:
	if not position_on_land(map, at):
		return false
	var feet: Vector2 = map.to_local(at + feet_offset)
	var cell: Vector2i = map.local_to_map(feet)
	if map.is_hero_exit(cell, peer_id):
		return true
	var atlas: Vector2i = (
		map.get_cell_atlas_coords(1, cell) if map.is_drawn(cell) else map.predict_cell(cell)[1]
	)
	var source := map.tile_set.get_source(TileCatalog.SOURCE_ID) as TileSetAtlasSource
	if source == null or not source.has_tile(atlas):
		return true
	var tile := source.get_tile_data(atlas, 0)
	var offset: Vector2 = feet - map.map_to_local(cell)
	for i in tile.get_collision_polygons_count(0):
		if Geometry2D.is_point_in_polygon(offset, tile.get_collision_polygon_points(0, i)):
			return false
	return true


static func is_clear_ground(map, cell: Vector2i) -> bool:
	## Walkable ground with no tree, bush or stones on it; generates the cell's chunk first.
	if not map.is_drawn(cell):
		map.generate_chunk(map.map_to_local(cell))
	if not map.is_walkable_land(cell):
		return false
	if map.get_cell_source_id(1, cell) != -1:
		return false
	return not RockVariants.has_atlas(map.get_cell_atlas_coords(map.GROUND_DECOR_LAYER, cell))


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


static func standing_position(map, cell: Vector2i) -> Vector2:
	var centre: Vector2 = map.map_to_local(cell)
	var north: Dictionary = map.structure_placement_at(cell + Vector2i.UP)
	if north.get("name") == "castle":
		# The player's body reaches 10 px above its feet. Allow one pixel
		# between its top and the castle's solid tile edge.
		centre.y += 3.0
	return centre
