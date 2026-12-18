extends RefCounted

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const TILE_SET := preload("res://art/flagoria/flagoria_tiles_v3.tres")

var tree: SceneTree


func _test_ground_cast_opacity() -> int:
	print("-- test_ground_cast_opacity")
	var map := WorldMap.new()
	map.tile_set = TILE_SET
	map.add_layer(-1)
	map.add_layer(-1)
	map.set_layer_z_index(0, -2)
	tree.root.add_child(map)
	var clock_processing := DayNight.is_processing()
	DayNight.set_process(false)
	var failures := _check_shadows(map)
	DayNight.stop()
	DayNight.set_process(clock_processing)
	map.free()
	if failures == 0:
		print("PASS test_ground_cast_opacity")
	return failures


func _check_shadows(map: WorldMap) -> int:
	var shadows := GroundShadows.for_map(map)
	if shadows == null or shadows.z_index != -2:
		printerr("FAIL missing ground shadow layer at z -2")
		return 1
	var plots := [["castle", 1, Vector2i.ZERO, 1], [DefenseStats.WOOD, 1, Vector2i(-8, 0), 0]]
	if map.replace_structures(plots) != plots.size():
		printerr("FAIL could not place the shadow test structures")
		return 1
	var casters := {}
	for child: Node in map.get_children():
		if child is Sprite2D and child.texture != null:
			casters[child.texture.resource_path] = child.transform
	var count := 0
	for child: Node in shadows.get_children():
		if child is Sprite2D:
			var projected: String = child.texture.resource_path
			var source := projected.replace("_shadow.png", ".png")
			if child.transform != casters.get(source):
				printerr("FAIL shadow is displaced from its rotated sprite: " + source)
				return 1
			count += 1
	if count != plots.size():
		printerr("FAIL shared layer does not contain both structure shadows")
		return 1
	var tree_cell := Vector2i(12, 12)
	map.set_cell(1, tree_cell, TileCatalog.SOURCE_ID, TileCatalog.TREE_BIRCH_BOTTOM)
	map.ground_changed.emit(Rect2i(tree_cell, Vector2i.ONE))
	var tiles := shadows.get_child(0) as TileMapLayer
	var birch := tiles.get_cell_tile_data(tree_cell)
	if birch == null or birch.texture_origin != Vector2i(-24, -8):
		printerr("FAIL birch projection does not align its bottom tile to the trunk")
		return 1
	return _check_opacity(shadows)


func _check_opacity(shadows: GroundShadows) -> int:
	var params := MapGenParams.new()
	for sample in [
		[180.0, true, 1.0],
		[390.0, true, 0.625],
		[480.0, true, 0.25],
		[570.0, true, 0.625],
		[480.0, false, 1.0]
	]:
		params.day_night_cycle = sample[1]
		DayNight.begin(params, sample[0])
		if shadows.modulate.a != sample[2]:
			printerr("FAIL incorrect ground shadow opacity at " + str(sample))
			return 1
	return 0
