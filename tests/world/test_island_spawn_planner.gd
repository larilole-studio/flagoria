extends "res://tests/helpers/test_helpers.gd"

const PeerWorldFixture := preload("res://tests/helpers/peer_world_fixture.gd")

const Planner = preload("res://Scripts/world/island_spawn_planner.gd")
const CellQueries = preload("res://Scripts/world/world_cell_queries.gd")


func _test_island_spawn_matrix() -> int:
	var scene := mount_main_scene()
	var map: TileMap = scene.get_node("World/worldMap")
	var castle := StartCastle.structure()
	var faults := 0
	var previous := MapGen.params
	for seed_value in [11, 42, 99]:
		MapGen.params = _seeded_world(seed_value)
		map.apply_map_params(MapGen.params)
		var first := Planner.new(map, seed_value)
		map.apply_map_params(MapGen.params)
		var repeat := Planner.new(map, seed_value)
		var islands := {}
		for case in [
			["--players=2", 2], ["--players=4", 4], ["--players=6", 6], ["--players=8", 8], ["", 8]
		]:
			var args := PackedStringArray(["--server"])
			if case[0] != "":
				args.append(case[0])
			var params: MapGenParams = WorldPersistence.load_server_input(args)["params"]
			var count: int = case[1]
			if params == null or params.starting_players != count:
				printerr("FAIL island spawns: expected ", count, " seats for ", args)
				faults += 1
				continue
			var anchors: Array[Vector2i] = repeat.plan(params.starting_players)
			if anchors.size() != count or anchors != first.plan(count):
				printerr(
					"FAIL island spawns: unstable slots for ", seed_value, "/", args, ": ", anchors
				)
				faults += 1
			var occupied := {}
			for anchor in anchors:
				if not islands.has(anchor):
					_trace_island(map, anchor, islands)
				if occupied.has(islands[anchor]):
					printerr(
						"FAIL island spawns: two homes on one island at ", seed_value, "/", count
					)
					faults += 1
				occupied[islands[anchor]] = true
				for cell: Vector2i in StructurePlacer.footprint(castle, anchor):
					if not CellQueries.on_land(map, cell):
						printerr("FAIL island spawns: wet footprint at ", cell)
						faults += 1
				if not map.predicted_clear(anchor + Vector2i.DOWN):
					printerr("FAIL island spawns: blocked gate at ", anchor)
					faults += 1
			faults += _check_spacing(anchors, 44.0, 540.0)
	MapGen.params = previous
	scene.queue_free()
	return faults


func _test_island_spawn_small_world() -> int:
	var scene := mount_main_scene()
	var map: TileMap = scene.get_node("World/worldMap")
	var params := _seeded_world(11)
	params.archipelago_island_count = 1
	params.archipelago_world_extent = 112
	map.apply_map_params(params)
	var planner := Planner.new(map, 11)
	var anchors := planner.plan(4)
	var faults := _check_spacing(anchors, 16.0, INF)
	if anchors.size() != 4 or planner.plan(4) != anchors:
		printerr("FAIL island spawns: the small-map fallback must fill four slots: ", anchors)
		faults += 1
	scene.queue_free()
	return faults


func _trace_island(map: TileMap, start: Vector2i, islands: Dictionary) -> void:
	var frontier: Array[Vector2i] = [start]
	islands[start] = start
	var visited := {start: true}
	while not frontier.is_empty():
		var cell: Vector2i = frontier.pop_back()
		for step in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = cell + step
			if visited.has(next):
				continue
			visited[next] = true
			if map.cell_altitude(next, map.biome_at(next)) > map.water_max_alt:
				islands[next] = start
				frontier.append(next)


func _check_spacing(anchors: Array[Vector2i], minimum: float, maximum: float) -> int:
	for i in anchors.size():
		for j in i:
			var distance := anchors[i].distance_to(anchors[j])
			if distance < minimum or distance > maximum:
				printerr(
					"FAIL island spawns: distance ",
					distance,
					" between ",
					anchors[i],
					" and ",
					anchors[j]
				)
				return 1
	return 0


func _seeded_world(seed_value: int) -> MapGenParams:
	var params := MapGenParams.make_world_defaults()
	params.altitude_seed = seed_value
	params.moisture_seed = seed_value + 1
	params.temperature_seed = seed_value + 2
	params.items_seed = seed_value + 3
	params.biome_seed = seed_value + 4
	return params


func _test_island_spawn_reload() -> int:
	var scene := mount_main_scene()
	var params := _seeded_world(42)
	params.starting_players = 2
	if PeerWorldFixture.open(scene, params, _free_udp_port()) != OK:
		scene.queue_free()
		return 1
	var map: TileMap = scene.get_node("World/worldMap")
	var host_home := StartCastle.home_anchor(map, 1)
	var result: Dictionary = scene.save_world("island_spawn_reload")
	scene.queue_free()
	await process_frame
	MapGen.reset_to_defaults()
	if result["error"] != "":
		printerr("FAIL island spawns: could not save the world: ", result["error"])
		return 1
	var path := ProjectSettings.globalize_path(result["path"])
	var input := WorldPersistence.load_server_input(
		PackedStringArray(["--server", "--players=8", "--save-file=" + path])
	)
	var saved: WorldSave = input.get("world")
	DirAccess.remove_absolute(path)
	if (
		saved == null
		or saved.params.starting_players != 2
		or saved.island_homes.size() != 2
		or saved.island_homes[0] != host_home
	):
		printerr("FAIL island spawns: the save did not preserve the home slots")
		return 1
	var restored := mount_main_scene()
	var error: Error = PeerWorldFixture.open(restored, saved.params, _free_udp_port(), saved)
	var restored_map: TileMap = restored.get_node("World/worldMap")
	var remote_home: Dictionary = restored_map.structure_placement_at(saved.island_homes[1])
	var ok: bool = (
		error == OK
		and StartCastle.home_anchor(restored_map, 1) == host_home
		and remote_home.get("start_castle", false)
		and restored_map.resolve_player_spawn() == host_home + Vector2i.DOWN
	)
	restored.queue_free()
	MapGen.reset_to_defaults()
	if not ok:
		printerr("FAIL island spawns: restored host and late-join homes differ from the save")
	return int(not ok)
