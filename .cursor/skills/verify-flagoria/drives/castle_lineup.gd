## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const WorldMap := preload("res://Scripts/world/TileMap.gd")


func run() -> void:
	if not await start_game():
		return
	var map: WorldMap = current_scene.get_node(WORLD_MAP)
	var castle := StructurePlacer.load_named("castle")
	var barracks := StructurePlacer.load_named("barracks")
	var sawmill := StructurePlacer.load_named("sawmill")
	for anchor: Vector2i in map.get_used_cells(0):
		var barracks_at := anchor + Vector2i(7, 0)
		var sawmill_at := anchor + Vector2i(12, 0)
		if (
			not map.can_place_structure(castle, anchor).is_empty()
			or not map.can_place_structure(barracks, barracks_at).is_empty()
			or not map.can_place_structure(sawmill, sawmill_at).is_empty()
		):
			continue
		if (
			not map.predicted_clear(anchor + Vector2i(4, 1))
			or not map.is_walkable_land(anchor + Vector2i(15, 0))
		):
			continue
		step("castle lineup")
		if (
			map.place_structure(castle, anchor, 1) <= 0
			or map.place_structure(barracks, barracks_at, 1) <= 0
			or map.place_structure(sawmill, sawmill_at, 1) <= 0
		):
			break
		var pine_at := anchor + Vector2i(15, 0)
		map.set_cell(1, pine_at, TileCatalog.SOURCE_ID, TileCatalog.TREE_PINE_BOTTOM)
		map.set_cell(1, pine_at + Vector2i.UP, TileCatalog.SOURCE_ID, TileCatalog.TREE_PINE_TOP)
		hero().global_position = map.to_global(map.map_to_local(anchor + Vector2i(4, 1)))
		for frame in 30:
			await physics_frame
		await snapshot("castle-lineup")
		done(true)
		return
	printerr("castle_lineup: no clear place for the lineup")
	done(false)
