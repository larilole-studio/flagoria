extends "res://tests/helpers/test_helpers.gd"
## Free-form palisade hit points and sword damage (#35).


func _scene() -> Dictionary:
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	return {"scene": scene, "world": world}


func _wall_line(world) -> Array[Vector2i]:
	var front: Vector2i = world.spawn_point
	for r in range(6, 40):
		var start: Vector2i = front + Vector2i(r, 0)
		var run: Array[Vector2i] = [start, start + Vector2i.RIGHT, start + Vector2i.RIGHT * 2]
		if run.all(
			func(c: Vector2i) -> bool:
				return world.predicted_clear(c) and not world._structures.has_cell(c)
		):
			return run
	return []


func _test_wall_health_damage_and_save() -> int:
	## Non-walls and castle auto-walls reject damage; fourteen hits reach zero
	## at 0 hp; a damaged segment keeps collision; saves keep hp under max.
	## Time cost: ~0.8 s in verify.
	print("-- test_wall_health_damage_and_save")
	var fail := 0
	var s := _scene()
	var world = s.world
	var params := _spawn_params(7, 0.0)
	params.ensure_seeds()
	s.scene.world_params = params
	world.apply_map_params(params)
	if world.damage_wall_cell(Vector2i(0, 0)) != -1:
		printerr("FAIL wall_health: damage on empty cell")
		fail += 1
	elif not world.place_start_castle(1):
		printerr("FAIL wall_health: no starting castle")
		fail += 1
	else:
		var auto_hit := false
		for cell: Vector2i in world.auto_structure_cells():
			if world.has_wall(cell):
				continue
			if world.damage_wall_cell(cell) != -1:
				printerr("FAIL wall_health: damage on structure auto-wall")
				fail += 1
			auto_hit = true
			break
		if not auto_hit:
			printerr("FAIL wall_health: no castle auto-wall cell")
			fail += 1
	var line := _wall_line(world)
	if fail == 0 and line.is_empty():
		printerr("FAIL wall_health: no walkable wall line")
		fail += 1
	elif fail == 0 and not world.place_wall_cells(line):
		printerr("FAIL wall_health: could not place the line")
		fail += 1
	elif fail == 0:
		var target := line[1]
		var left: int = world.damage_wall_cell(target)
		if world.wall_hp(line[0]) != 14 or left != 13:
			printerr("FAIL wall_health: first hit want 13, got %d" % left)
			fail += 1
		else:
			var snap := StructureSaves.to_changes(world)
			world.replace_wall_cells_from_host([])
			if StructureSaves.restore(snap, world) < line.size():
				printerr(
					(
						"FAIL wall_health: restore placed %d walls, want %d"
						% [world.free_wall_cells().size(), line.size()]
					)
				)
				fail += 1
			elif world.wall_hp(target) != 13:
				printerr("FAIL wall_health: reloaded hp want 13, got %d" % world.wall_hp(target))
				fail += 1
		if fail == 0:
			for remaining in range(12, -1, -1):
				var actual: int = world.damage_wall_cell(target)
				if actual != remaining:
					printerr("FAIL wall_health: hit left %d HP, expected %d" % [actual, remaining])
					fail += 1
					break
			if world.wall_hp(target) != 0:
				printerr("FAIL wall_health: wall still had health after fourteen hits")
				fail += 1
		if fail == 0:
			for _hit in 13:
				world.damage_wall_cell(line[0])
			var atlas: Vector2i = world.get_cell_atlas_coords(1, line[0])
			var piece_name := WallBuilder.atlas_wall_name(atlas)
			var src := world.tile_set.get_source(TileCatalog.SOURCE_ID) as TileSetAtlasSource
			var td := src.get_tile_data(atlas, 0) if src != null and src.has_tile(atlas) else null
			if world.wall_hp(line[0]) != 1 or td == null or td.get_collision_polygons_count(0) == 0:
				printerr(
					(
						"FAIL wall_health: damaged piece %s hp %d should block"
						% [piece_name, world.wall_hp(line[0])]
					)
				)
				fail += 1
	if fail == 0:
		var cell := line[1]
		var legacy := {WorldSave.chunk_key(cell): {WorldSave.cell_key(cell): {"wall": "stone"}}}
		world.replace_wall_cells_from_host([])
		if (
			StructureSaves.restore(legacy, world) != 1
			or world.wall_state(cell).get("family") != WallSolver.STONE
			or world.wall_state(cell).get("level") != 6
			or world.wall_state(cell).get("owner") != 0
			or world.wall_hp(cell) != 28
		):
			printerr("FAIL wall_health: legacy stone wall did not load at full health")
			fail += 1
		elif world.damage_wall_cell(cell, 30) != 0:
			printerr("FAIL wall_health: an overkill hit must stop at zero")
			fail += 1
	s.scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_wall_health_damage_and_save")
	return fail


func _test_structure_wall_classification() -> int:
	var cases := {
		TileCatalog.WALL_H: true,
		TileCatalog.PALISADE_H: true,
		TileCatalog.WALL_GATE_H: true,
		TileCatalog.WALL_GATE_H_OPEN: true,
		TileCatalog.PALISADE_GATE_V_OPEN: true,
		Vector2i(0, 5): false,  # TOWER_STONE_NW_X
		TileCatalog.TOWER_WOOD_POST: false,
	}
	for atlas: Vector2i in cases:
		if WallBuilder.is_structure_wall(atlas) != cases[atlas]:
			printerr("FAIL structure_wall_classification at ", atlas)
			return 1
	print("PASS test_structure_wall_classification")
	return 0
