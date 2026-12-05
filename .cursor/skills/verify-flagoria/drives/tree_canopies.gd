## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const TREES := [
	TileCatalog.TREE,
	TileCatalog.TREE_BUSHY,
	TileCatalog.PINE,
	TileCatalog.TREE_BIRCH_BOTTOM,
]


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	step("review generated trees beside the hero and starting castle")
	if not await wait_until(func() -> bool: return _scene_in_view(map), 6.0):
		_fail("no generated trees and starting castle in view")
		return
	await snapshot("trees-at-the-castle")
	done(true)


func _scene_in_view(map: TileMap) -> bool:
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var visible := root.get_visible_rect()
	var tree := false
	for y in range(-12, 13):
		for x in range(-12, 13):
			var cell := origin + Vector2i(x, y)
			if map.get_cell_atlas_coords(FOLIAGE_LAYER, cell) not in TREES:
				continue
			var point := map.get_global_transform_with_canvas() * map.map_to_local(cell)
			if visible.has_point(point):
				tree = true
				break
		if tree:
			break
	for placement: Dictionary in map.placed_structures().values():
		var anchor: Vector2i = placement["anchor"]
		var point := map.get_global_transform_with_canvas() * map.map_to_local(anchor)
		if placement.get("name") == "castle" and visible.has_point(point):
			return tree
	return false
