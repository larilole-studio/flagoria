extends RefCounted
## Draw a character above the caps while its standing body grazes a wall.

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const WALL_CAP_LAYER := 6
const WALL_COVER_FRACTION := 2.0 / 3.0

static var _wall_atlases: Dictionary = {}


static func apply(character: Node2D, map: TileMap, body_rect: Rect2) -> void:
	var cover := wall_cover(map, character.global_position, body_rect)
	# A graze keeps the head above the wall. Open ground and deep overlap
	# keep the normal layer order, including foliage above the character.
	if cover <= 0.0 or cover >= WALL_COVER_FRACTION:
		character.z_index = 0
	else:
		character.z_index = map.get_layer_z_index(WALL_CAP_LAYER) + 1


static func wall_cover(map: TileMap, feet: Vector2, body_rect: Rect2) -> float:
	## Share of the body rect that lies on a wall or castle foundation. 0 when clear.
	if map == null:
		return 0.0
	var body := Rect2(feet + body_rect.position, body_rect.size)
	var area := body.size.x * body.size.y
	if area <= 0.0:
		return 0.0
	var covered := 0.0
	var top_left := map.local_to_map(map.to_local(body.position))
	var bottom_right := map.local_to_map(map.to_local(body.end - Vector2(0.01, 0.01)))
	for y in range(mini(top_left.y, bottom_right.y), maxi(top_left.y, bottom_right.y) + 1):
		for x in range(mini(top_left.x, bottom_right.x), maxi(top_left.x, bottom_right.x) + 1):
			var cell := Vector2i(x, y)
			if not _is_wall(map, cell, feet):
				continue
			var center := map.to_global(map.map_to_local(cell))
			var tile := Vector2(map.tile_set.tile_size)
			var wall := Rect2(center - tile * 0.5, tile)
			var hit := body.intersection(wall)
			if hit.size.x > 0.0 and hit.size.y > 0.0:
				covered += hit.size.x * hit.size.y
	return covered / area


static func _is_wall(map: TileMap, cell: Vector2i, feet: Vector2) -> bool:
	var atlas := map.get_cell_atlas_coords(1, cell)
	if (
		(map is WorldMap and map.is_castle_foundation(cell))
		or atlas == TileCatalog.CASTLE_KEEP_SOLID
	):
		# The elevated keep covers characters behind it. Only feet in front
		# of the foundation should move a character over the sprite.
		var south_edge := map.map_to_local(cell).y + map.tile_set.tile_size.y / 2.0
		return map.to_local(feet).y >= south_edge
	_ensure_wall_atlases()
	return _wall_atlases.has(atlas)


static func _ensure_wall_atlases() -> void:
	if not _wall_atlases.is_empty():
		return
	for tile_name: String in TileCatalog.TILES:
		if (
			not tile_name.begins_with("WALL_")
			and not tile_name.begins_with("PALISADE_")
			and not tile_name.begins_with("TOWER_STONE_")
		):
			continue
		_wall_atlases[TileCatalog.TILES[tile_name]["atlas"]] = true
