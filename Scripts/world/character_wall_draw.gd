extends RefCounted
## Draw characters over wall grazes and in front of elevated towers.

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const WALL_CAP_LAYER := 6
const WALL_COVER_FRACTION := 2.0 / 3.0

static var _wall_atlases: Dictionary = {}


static func apply(character: Node2D, map: TileMap, body_rect: Rect2) -> void:
	character.z_index = _foreground_layer(map, character.global_position, body_rect)


static func _foreground_layer(map: TileMap, feet: Vector2, body_rect: Rect2) -> int:
	if map == null:
		return 0
	var body := Rect2(feet + body_rect.position, body_rect.size)
	var area := body.size.x * body.size.y
	if area <= 0.0:
		return 0
	var world := map as WorldMap
	var local_feet_y := map.to_local(feet).y
	var body_top := map.to_local(body.position).y
	var in_front_of_tower := false
	var covered := 0.0
	var top_left := map.local_to_map(map.to_local(body.position))
	var bottom_right := map.local_to_map(map.to_local(body.end - Vector2(0.01, 0.01)))
	for y in range(mini(top_left.y, bottom_right.y), maxi(top_left.y, bottom_right.y) + 1):
		for x in range(mini(top_left.x, bottom_right.x), maxi(top_left.x, bottom_right.x) + 1):
			var cell := Vector2i(x, y)
			var tower_front := (
				world.structure_front_y_at(cell, DefenseStats.WOOD) if world != null else INF
			)
			if tower_front != INF:
				# The hidden ring is collision. The sprite base determines draw order.
				in_front_of_tower = (
					in_front_of_tower or (local_feet_y >= tower_front and body_top < tower_front)
				)
				continue
			if not _is_wall(map, cell, local_feet_y):
				continue
			var center := map.to_global(map.map_to_local(cell))
			var tile := Vector2(map.tile_set.tile_size)
			var wall := Rect2(center - tile * 0.5, tile)
			var hit := body.intersection(wall)
			if hit.size.x > 0.0 and hit.size.y > 0.0:
				covered += hit.size.x * hit.size.y
	# Open ground and deep wall overlap keep the regular wall and foliage order.
	if covered > 0.0 and covered < area * WALL_COVER_FRACTION:
		return map.get_layer_z_index(WALL_CAP_LAYER) + 1
	return map.get_layer_z_index(1) + 1 if in_front_of_tower else 0


static func _is_wall(map: TileMap, cell: Vector2i, feet_y: float) -> bool:
	var atlas := map.get_cell_atlas_coords(1, cell)
	# The elevated keep covers characters behind its foundation.
	var world := map as WorldMap
	var castle_front := world.structure_front_y_at(cell, &"castle") if world != null else INF
	if castle_front != INF:
		return feet_y >= castle_front
	if atlas == TileCatalog.CASTLE_KEEP_SOLID:
		return feet_y >= map.map_to_local(cell).y + map.tile_set.tile_size.y / 2.0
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
