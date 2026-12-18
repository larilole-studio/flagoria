extends RefCounted

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const TILE_SET := preload("res://art/flagoria/flagoria_tiles_v3.tres")
const STRUCTURE_LAYERS := [
	"CastleGroundCasts", "GroundCasts", "ProductionGroundCasts", "WallGroundCasts"
]

var tree: SceneTree


func _test_ground_cast_opacity() -> int:
	print("-- test_ground_cast_opacity")
	var failures := _check_map_layers() + _check_map_layers()
	if failures == 0:
		print("PASS test_ground_cast_opacity")
	return failures


func _check_map_layers() -> int:
	var map := WorldMap.new()
	map.tile_set = TILE_SET
	map.add_layer(-1)
	map.add_layer(-1)
	map.set_layer_z_index(0, -2)
	tree.root.add_child(map)
	var clock_processing := DayNight.is_processing()
	DayNight.set_process(false)
	DayNight.begin(MapGenParams.new(), 480.0)
	var failures := 0
	var trees := TreeCasts.new(map)
	map.add_child(trees)
	failures += _check_layer(trees, map.get_layer_z_index(0))
	var plots := [
		["castle", 1, Vector2i.ZERO, 0],
		[DefenseStats.WOOD, 1, Vector2i(-8, 0), 0],
		["mine", 1, Vector2i(8, 0), 0],
	]
	map.replace_structures(plots)
	map.replace_wall_cells_from_host([Vector2i(0, 8), Vector2i(1, 8)])
	for layer: String in STRUCTURE_LAYERS:
		var casts := map.get_node_or_null(layer) as Node2D
		if casts == null:
			printerr("FAIL missing ground cast layer " + layer)
			failures += 1
		else:
			failures += _check_layer(casts, map.get_layer_z_index(0))
	DayNight.stop()
	DayNight.set_process(clock_processing)
	map.free()
	return failures


func _check_layer(casts: Node2D, ground_z: int) -> int:
	if casts.z_index != ground_z:
		printerr("FAIL %s must draw on the ground layer" % casts.name)
		return 1
	if casts.self_modulate.a != 0.25:
		printerr("FAIL %s starts at night with alpha %s" % [casts.name, casts.self_modulate.a])
		return 1
	return _check_curve(casts)


func _check_curve(casts: Node2D) -> int:
	var params := MapGenParams.new()
	var failures := 0
	for sample in [
		[180.0, true, 1.0],
		[181.0, true, 1.0],
		[390.0, true, 0.625],
		[390.01, true, 0.625],
		[480.0, true, 0.25],
		[481.0, true, 0.25],
		[570.0, true, 0.625],
		[480.0, false, 1.0],
	]:
		params.day_night_cycle = sample[1]
		DayNight.begin(params, sample[0])
		if casts.self_modulate.a != sample[2]:
			printerr("FAIL %s sample %s got %s" % [casts.name, sample, casts.self_modulate.a])
			failures += 1
	DayNight.begin(MapGenParams.new(), 480.0)
	DayNight.stop()
	if casts.self_modulate.a != 1.0:
		printerr("FAIL %s retains night opacity after the clock stops" % casts.name)
		failures += 1
	DayNight.begin(MapGenParams.new(), 480.0)
	return failures
