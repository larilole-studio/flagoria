extends "res://tests/helpers/test_helpers.gd"

const RuinFixture := preload("res://tests/helpers/ruin_fixture.gd")
const Planner := preload("res://Scripts/world/ruined_kingdom_planner.gd")
const RuinedSites := preload("res://Scripts/world/ruined_sites.gd")
# Digests cover ordered plots, pieces, rotations, walls, gate and approach cells.
const EXPECTED := {
	"Small": "8ecb3be0d4f15d7f7baa71e895e477e6da9537821b0e484f1c6e2528dc74504d",
	"Medium": "7f4e4741bcc4371c83a14d8bbb5c4cee47afb3479719c42ba495a63d0086a776",
	"Big": "1c2c519c4f1f1abe3a8739a521310de9e05939d3d3ec650bfcf15592a52a67b0",
	"Home Island": "90532efbc09d57df8a55d8d1d56ff7d1a364ce8865ca7037827cc0e886ea7d95",
	"Legacy": "3c10a09e208097c02b6831409ed4fd2fd4caf64a32cac9f8d8309beafa6902f2",
	"Unbounded": "90532efbc09d57df8a55d8d1d56ff7d1a364ce8865ca7037827cc0e886ea7d95",
	"Marine": "90532efbc09d57df8a55d8d1d56ff7d1a364ce8865ca7037827cc0e886ea7d95",
	"Dry Big": "fa4ef975f2ff05838a558e0c80f500be0290c6832b94b0c129336a207b27a4fb",
}


func _test_ruin_planner_disabled() -> int:
	var params := MapGenParams.make_world_defaults()
	# A null map makes any attempt to send a terrain query fail the test.
	var result := Planner.plan(null, params, Vector2i.ZERO)
	if not result.sites.is_empty() or result.probed != 0 or not result.rejected.is_empty():
		printerr("FAIL ruined kingdoms: default planner queried the map")
		return 1
	return 0


func _test_ruin_count_override() -> int:
	var params := MapGenParams.make_world_defaults()
	params.set_island_size(2)
	(
		params
		. from_dict(
			{
				"altitude_seed": 43,
				"moisture_seed": 44,
				"temperature_seed": 45,
				"items_seed": 46,
				"biome_seed": 47,
				"starting_players": 8,
				"ruin_site_count": 21.0,
				"island_radius": 0,
				"boundary_falloff_tiles": 16,
				"altitude_frequency": 0.002,
				"moisture_frequency": 0.004,
				"archipelago_island_radius": 66,
				"archipelago_jitter": 0.16,
				"island_falloff": 0.75,
				"oceanic_island_density": 0.8,
				"tree_min_chance": 0.55,
				"bush_min_chance": 0.30,
				"flower_min_chance": 0.55,
				"pine_min_chance": 0.60,
			}
		)
	)
	var scene := mount_main_scene()
	scene.prepare_world(params, false, null, true)
	var map: TileMap = scene.get_node("World/worldMap")
	var registry = RuinedSites.for_map(map)
	var sites: Array = registry.snapshot()
	var citadels := sites.filter(func(row): return row[1] == "abandoned")
	registry.restore(sites)
	var restored: Array = registry.snapshot()
	var homes: Array[Vector2i] = scene.get_node("PlayerSessions").island_homes
	scene.queue_free()
	await process_frame
	MapGen.reset_to_defaults()
	if homes.size() != 8 or sites.size() != 21 or citadels.size() != 7 or restored != sites:
		printerr(
			(
				"FAIL ruin count: %d homes, %d sites, %d citadels, %d restored"
				% [homes.size(), sites.size(), citadels.size(), restored.size()]
			)
		)
		return 1
	return 0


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
		var result := Planner.plan(map, params, spawn, true)
		var elapsed_ms := (Time.get_ticks_usec() - started) / 1000.0
		durations_ms.append(elapsed_ms)
		print(
			(
				"RUIN_PLAN %s %.1fms %d sites %d probes rejected=%s"
				% [fixture, elapsed_ms, result.sites.size(), result.probed, result.rejected]
			)
		)
		var geometry: Array[Dictionary] = result.sites.duplicate(true)
		for site in geometry:
			site.erase("occupied")
		var digest := var_to_str(geometry).sha256_text()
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
	var forward := Planner.plan(map, params, spawn, true)
	var scene := mount_main_scene()
	var other: TileMap = scene.get_node("World/worldMap")
	other.apply_map_params(params)
	painted.reverse()
	for cell in painted:
		other.generate_chunk(other.map_to_local(cell))
	var reverse := Planner.plan(other, params, spawn, true)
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
	var result := Planner.plan(map, params, spawn, true)
	for site: Dictionary in result.sites:
		if site.plot.has_point(obstructed):
			printerr("FAIL ruined kingdoms: accepted an obstructed footprint at ", obstructed)
			return 1
	return 0


func _test_occupied_ruin_seed_matrix() -> int:
	var scene := mount_main_scene()
	var map: TileMap = scene.get_node("World/worldMap")
	var failures := 0
	var occupied := 0
	var abandoned := 0
	for seed_value in [11, 42, 99]:
		var params := RuinFixture.params(seed_value)
		map.apply_map_params(params)
		var spawn: Vector2i = map.resolve_player_spawn()
		var result := Planner.plan(map, params, spawn, true)
		if result.sites != Planner.plan(map, params.duplicate_params(), spawn, true).sites:
			printerr("FAIL occupied ruins: selection changed on replay for seed ", seed_value)
			failures += 1
		for site: Dictionary in result.sites:
			if site.occupied:
				occupied += 1
				if site.gate == null:
					printerr("FAIL occupied ruins: occupied ruin has no perimeter gate")
					failures += 1
			elif site.gate != null:
				abandoned += 1
	if occupied == 0 or abandoned == 0:
		printerr("FAIL occupied ruins: seed matrix must include empty and guarded citadels")
		failures += 1
	scene.queue_free()
	await process_frame
	return failures
