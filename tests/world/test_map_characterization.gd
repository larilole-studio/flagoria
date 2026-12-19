extends "res://tests/helpers/test_helpers.gd"
## Pinned map output for fixed seeds (Scripts/world/TileMap.gd).

const MAIN_SCENE := preload("res://flagoria_main.tscn")


func _test_map_characterization() -> int:
	## Fixed MapGenParams seeds + generate_chunk; compare atlas coords on layers 0 and 1.
	print("-- test_map_characterization")
	const CHUNK_POS := Vector2(0, 0)

	# cell -> [layer0 atlas, layer1 atlas]  (Vector2i(-1,-1) = empty)
	var expected := {
		Vector2i(-16, -16): [Vector2i(-1, -1), Vector2i(-1, -1)],
		Vector2i(12, 6): [Vector2i(18, 9), Vector2i(-1, -1)],
		Vector2i(13, 6): [Vector2i(22, 13), Vector2i(-1, -1)],
		Vector2i(14, 6): [Vector2i(5, 0), Vector2i(-1, -1)],
		Vector2i(14, 11): [Vector2i(6, 0), Vector2i(-1, -1)],
		Vector2i(14, 7): [Vector2i(5, 1), Vector2i(7, 3)],
		Vector2i(0, 0): [Vector2i(-1, -1), Vector2i(-1, -1)],
		Vector2i(8, -8): [Vector2i(-1, -1), Vector2i(-1, -1)],
		Vector2i(-8, 8): [Vector2i(-1, -1), Vector2i(-1, -1)],
		Vector2i(15, 15): [Vector2i(20, 8), Vector2i(-1, -1)],
		Vector2i(15, 6): [Vector2i(6, 0), Vector2i(7, 3)],
	}

	var scene = MAIN_SCENE.instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	if world == null:
		printerr("FAIL: World/worldMap missing")
		return 1

	var params = _pre_biome_defaults()
	params.altitude_seed = 2
	params.moisture_seed = 7
	params.temperature_seed = 12
	params.items_seed = 17
	world.apply_map_params(params)
	world.generate_chunk(CHUNK_POS)

	var fail := 0
	for cell in expected.keys():
		var want = expected[cell]
		var got0: Vector2i = world.get_cell_atlas_coords(0, cell)
		var got1: Vector2i = world.get_cell_atlas_coords(1, cell)
		if got0 != want[0] or got1 != want[1]:
			printerr(
				(
					"FAIL cell=%s expected l0=%s l1=%s got l0=%s l1=%s"
					% [cell, want[0], want[1], got0, got1]
				)
			)
			fail += 1

	if fail == 0:
		print("PASS test_map_characterization (%s cells)" % expected.size())
	scene.queue_free()
	return fail


func _test_legacy_island_preset_saves() -> int:
	print("-- test_legacy_island_preset_saves")
	# SHA-256 of the predicted atlas bytes in a 341-by-341 window on the
	# previous generator. It includes coastlines, outer islands and plants.
	const EXPECTED := [
		"5e27743e212dd1e218267248ca6b25e8aec388b0faf701abaec6033d30fcd057",
		"f2b447059a809a63f327ae6e44de4e70cabc69753b79afb8c72c44c542a82afc",
		"fe8e4cfe1c6bc66315db945e72eb886c92a8dd7387bf570e57586b57072f8f1c",
	]
	var scene = MAIN_SCENE.instantiate()
	root.add_child(scene)
	var world: TileMap = scene.get_node("World/worldMap")
	var failures := 0
	for choice in EXPECTED.size():
		var p := MapGenParams.make_world_defaults()
		p.set_island_size(choice)
		p.altitude_seed = 42
		p.moisture_seed = 43
		p.temperature_seed = 44
		p.items_seed = 45
		p.biome_seed = 46
		var saved := MapSave.save_map(p, "legacy_island_preset_%d" % choice)
		if saved["error"] != "":
			printerr("FAIL legacy_island_preset_saves: ", saved["error"])
			failures += 1
			continue
		var path: String = saved["path"]
		var document: Dictionary = MapSave.read_document(path)["data"]
		document["params"].erase("home_island_radius")
		document["params"].erase("terrain_stones")
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(document))
		file.close()
		var loaded := MapSave.load_map(path)
		DirAccess.remove_absolute(path)
		if loaded["error"] != "" or loaded["params"].island_size_choice() != choice:
			printerr("FAIL legacy_island_preset_saves: old preset %d did not load" % choice)
			failures += 1
			continue
		world.apply_map_params(loaded["params"])
		var bytes := PackedByteArray()
		for y in range(-170, 171):
			for x in range(-170, 171):
				for tile: Vector2i in world.predict_cell(Vector2i(x, y)):
					bytes.append(tile.x + 1)
					bytes.append(tile.y + 1)
		var hash_context := HashingContext.new()
		hash_context.start(HashingContext.HASH_SHA256)
		hash_context.update(bytes)
		if hash_context.finish().hex_encode() != EXPECTED[choice]:
			printerr(
				"FAIL legacy_island_preset_saves: preset %d generated different tiles" % choice
			)
			failures += 1
	scene.queue_free()
	if failures == 0:
		print("PASS test_legacy_island_preset_saves")
	return failures
