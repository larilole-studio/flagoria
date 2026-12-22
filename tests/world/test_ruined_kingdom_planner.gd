extends "res://tests/helpers/test_helpers.gd"

const Planner := preload("res://Scripts/world/ruined_kingdom_planner.gd")
# Digests cover ordered plots, pieces, rotations, walls, gate and approach cells.
const EXPECTED := {
	"Small": "1e68e50e3eaec0495c26ebc3848f5eb30e2f7ca15f608bf93c62a0c2e59e0953",
	"Medium": "32403c36a33d10ea2b804486be691c9e0f77deaa45a1f2030f628d91b9c20c30",
	"Big": "0b3f92f47a28a0538806d18cc2e3b1655afd0ccdee08a3a21d68a7839fd17985",
	"Home Island": "90532efbc09d57df8a55d8d1d56ff7d1a364ce8865ca7037827cc0e886ea7d95",
	"Legacy": "ee8d28fe8cf4d39564e14a3c5b2013182d53ba57a44f13232698d97a1fb43da5",
	"Unbounded": "90532efbc09d57df8a55d8d1d56ff7d1a364ce8865ca7037827cc0e886ea7d95",
	"Marine": "90532efbc09d57df8a55d8d1d56ff7d1a364ce8865ca7037827cc0e886ea7d95",
	"Dry Big": "292626fd068288b42bdb9a3b3485207ae8e332879f19d5facf9118d2634cfaa8",
}


func _test_ruin_planner_disabled() -> int:
	var params := MapGenParams.make_world_defaults()
	# A null map makes any attempt to send a terrain query fail the test.
	var result := Planner.plan(null, params, Vector2i.ZERO)
	if result.sites.is_empty() and result.probed == 0 and result.rejected.is_empty():
		return 0
	printerr("FAIL ruined kingdoms: default planner queried the map")
	return 1


func _test_ruin_planner_seed_matrix() -> int:
	var failures := 0
	var durations_ms: Array[float] = []
	for fixture: String in EXPECTED:
		var scene := mount_main_scene()
		var map: TileMap = scene.get_node("World/worldMap")
		var params := _fixture_params(fixture)
		map.apply_map_params(params)
		var spawn: Vector2i = map.resolve_player_spawn() if fixture != "Marine" else Vector2i.ZERO
		var started := Time.get_ticks_usec()
		var result := Planner.plan(map, params, spawn)
		var elapsed_ms := (Time.get_ticks_usec() - started) / 1000.0
		durations_ms.append(elapsed_ms)
		print(
			(
				"RUIN_PLAN %s %.1fms %d sites %d probes rejected=%s"
				% [fixture, elapsed_ms, result.sites.size(), result.probed, result.rejected]
			)
		)
		var digest := var_to_str(result.sites).sha256_text()
		if digest != EXPECTED[fixture]:
			printerr("FAIL ruined kingdoms %s: descriptor digest %s" % [fixture, digest])
			failures += 1
		if result.probed <= 0 or result.probed > 384:
			printerr("FAIL ruined kingdoms %s: %d anchors" % [fixture, result.probed])
			failures += 1
		if fixture == "Marine" and not result.sites.is_empty():
			printerr("FAIL ruined kingdoms: marine map produced sites")
			failures += 1
		failures += _check_geometry(map, spawn, result.sites)
		if fixture == "Small" or fixture == "Dry Big":
			failures += await _check_paint_order(map, params, spawn, result.sites)
		if fixture == "Dry Big":
			failures += _check_obstructed_footprint(map, params, spawn, result.sites)
		scene.queue_free()
		await process_frame
	durations_ms.sort()
	print("RUIN_PLAN enabled median %.1fms" % ((durations_ms[3] + durations_ms[4]) / 2.0))
	return failures


func _fixture_params(fixture: String) -> MapGenParams:
	var params := MapGenParams.make_world_defaults()
	var preset := MapGenParams.ISLAND_SIZE_LABELS.find(fixture)
	if preset >= 0:
		params.set_island_size(preset)
	else:
		params = MapGenParams.make_defaults()
	if fixture == "Legacy":
		params.set_island_size(0)
		params.biome_frequency = 0.0
	if fixture == "Marine":
		params.water_max_alt = 1.0
	if fixture == "Dry Big":
		# A buildable archipelago exercises both layouts even if ordinary presets roll short.
		params.set_island_size(2)
		params.biome_frequency = 0.0
		params.altitude_frequency = 0.001
		params.tree_min_chance = 1.0
		params.bush_min_chance = 1.0
		params.flower_min_chance = 1.0
	params.altitude_seed = 42
	params.moisture_seed = 43
	params.temperature_seed = 44
	params.items_seed = 45
	params.biome_seed = 46
	params.ruined_kingdoms = true
	return params


func _check_geometry(map: TileMap, spawn: Vector2i, sites: Array) -> int:
	var plots: Array[Rect2i] = []
	for site: Dictionary in sites:
		var plot: Rect2i = site.plot
		if plot.grow(2).intersects(Rect2i(spawn - Vector2i(72, 72), Vector2i(145, 145))):
			printerr("FAIL ruined kingdoms: plot approaches the protected spawn")
			return 1
		for other in plots:
			if plot.grow(64).intersects(other):
				printerr("FAIL ruined kingdoms: sites are less than 64 cells apart")
				return 1
		plots.append(plot)
		for y in range(plot.position.y - 2, plot.end.y + 2):
			for x in range(plot.position.x - 2, plot.end.x + 2):
				if not map.ground_is_walkable(map.predict_cell(Vector2i(x, y))[0]):
					printerr(
						"FAIL ruined kingdoms: site or apron contains water at ", Vector2i(x, y)
					)
					return 1
		if plot.has_point(site.approach) or not plot.grow(2).has_point(site.approach):
			printerr("FAIL ruined kingdoms: approach is outside the exterior apron")
			return 1
		for piece: Dictionary in site.pieces:
			var blueprint := StructurePlacer.load_named(piece.name)
			var reasons: Array[String] = map.can_place_structure(
				blueprint, piece.anchor, piece.rotation
			)
			if not reasons.is_empty():
				printerr("FAIL ruined kingdoms: unplaceable piece ", piece, " ", reasons)
				return 1
	return 0


func _check_paint_order(map: TileMap, params: MapGenParams, spawn: Vector2i, sites: Array) -> int:
	var painted: Array[Vector2i] = [spawn]
	for site: Dictionary in sites:
		painted.append(site.center)
	for cell in painted:
		map.generate_chunk(map.map_to_local(cell))
	var forward := Planner.plan(map, params, spawn)
	var scene := mount_main_scene()
	var other: TileMap = scene.get_node("World/worldMap")
	other.apply_map_params(params)
	painted.reverse()
	for cell in painted:
		other.generate_chunk(other.map_to_local(cell))
	var reverse := Planner.plan(other, params, spawn)
	scene.queue_free()
	await process_frame
	if forward.sites != sites or reverse.sites != sites:
		printerr("FAIL ruined kingdoms: chunk paint order changed proposals")
		return 1
	return 0


func _check_obstructed_footprint(
	map: TileMap, params: MapGenParams, spawn: Vector2i, sites: Array
) -> int:
	if sites.is_empty():
		printerr("FAIL ruined kingdoms: dry Big fixture produced no site to obstruct")
		return 1
	var obstructed: Vector2i = sites[0].castle_flag
	var obstruction: Array[Vector2i] = [obstructed]
	if not map.place_wall_cells(obstruction, 1):
		printerr("FAIL ruined kingdoms: could not place the fixture wall")
		return 1
	var result := Planner.plan(map, params, spawn)
	for site: Dictionary in result.sites:
		if site.plot.has_point(obstructed):
			printerr("FAIL ruined kingdoms: accepted an obstructed footprint at ", obstructed)
			return 1
	return 0
