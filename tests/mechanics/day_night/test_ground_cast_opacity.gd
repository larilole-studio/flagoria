extends RefCounted

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const TILE_SET := preload("res://art/flagoria/flagoria_tiles_v3.tres")
const LAYERS := [preload("res://Scripts/mechanics/trees/tree_casts.gd")]

var tree: SceneTree


func _test_ground_cast_opacity() -> int:
	print("-- test_ground_cast_opacity")
	var map := WorldMap.new()
	map.tile_set = TILE_SET
	tree.root.add_child(map)
	var clock_processing := DayNight.is_processing()
	DayNight.set_process(false)
	DayNight.begin(MapGenParams.new(), 480.0)
	var failures := 0
	for layer: GDScript in LAYERS:
		var casts: Node2D = layer.new(map)
		map.add_child(casts)
		if casts.self_modulate.a != 0.25:
			printerr("FAIL %s starts at night with alpha %s" % [casts.name, casts.self_modulate.a])
			failures += 1
		else:
			failures += _check_curve(casts)
		casts.free()
	DayNight.stop()
	DayNight.set_process(clock_processing)
	map.free()
	if failures == 0:
		print("PASS test_ground_cast_opacity")
	return failures


func _check_curve(casts: Node2D) -> int:
	var params := MapGenParams.new()
	var failures := 0
	for sample in [
		[180.0, true, 1.0, true],
		[181.0, true, 1.0, false],
		[390.0, true, 0.625, true],
		[390.01, true, 0.625, false],
		[480.0, true, 0.25, true],
		[481.0, true, 0.25, false],
		[570.0, true, 0.625, true],
		[480.0, false, 1.0, true],
		[480.0, false, 1.0, false],
	]:
		params.day_night_cycle = sample[1]
		DayNight.begin(params, sample[0])
		var written: bool = casts.call("update_day_night_opacity")
		if casts.self_modulate.a != sample[2] or written != sample[3]:
			printerr(
				(
					"FAIL %s sample %s got %s, write=%s"
					% [
						casts.name,
						sample,
						casts.self_modulate.a,
						written,
					]
				)
			)
			failures += 1
	DayNight.begin(MapGenParams.new(), 480.0)
	return failures
