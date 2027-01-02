extends "res://tests/helpers/dedicated_join_helpers.gd"
## Edit the world through a real client, then join a new dedicated process.

const ALTITUDE_SEED := 2201
const NO_CELL := Vector2i(0x7fffffff, 0x7fffffff)


func _test_dedicated_world_restart() -> int:
	print("-- test_dedicated_world_restart")
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL dedicated_world_restart found no free UDP port")
		return 1
	var path := MapSave.path_for("test_dedicated_world_restart_%d" % port)
	var args: Array[String] = ["--save-file=" + path]
	var params := MapGenParams.make_defaults()
	params.altitude_seed = ALTITUDE_SEED
	params.moisture_seed = 2202
	params.temperature_seed = 2203
	params.items_seed = 2204
	params.biome_seed = 2205
	params.starting_players = 2
	var input := MapSave.save_map(params, "test_trader_homes_%d" % port)
	if not input["error"].is_empty():
		printerr("FAIL dedicated_world_restart could not save world parameters")
		return 1
	var host := await ready_dedicated_test_host(
		port, "dedicated_world_restart initial boot", input["path"], args, ["--time-scale", "8"]
	)
	DirAccess.remove_absolute(input["path"])
	if host.is_empty():
		return 1
	var scene = mount_main_scene()
	var player := await _join(scene, port)
	var edited := await _edit(scene, player) if player != null else {}
	var ok := not edited.is_empty() and await _wait_for_home_traders(scene)
	if ok:
		ok = await wait_until(func() -> bool: return _has_autosave(path, edited), 18000)
		if not ok:
			printerr(
				"FAIL dedicated_world_restart expected autosave with %s at %s" % [edited, path]
			)
	await _close_client(scene)
	if ok:
		var pid: int = host["pid"]
		ok = (
			OS.execute("kill", ["-TERM", str(pid)]) == 0
			and await wait_until(func() -> bool: return not OS.is_process_running(pid), 8000)
			and OS.get_process_exit_code(pid) == 0
			and dedicated_test_host_log(host).count("Dedicated server stopped.") == 1
		)
		if not ok:
			printerr("FAIL dedicated_world_restart expected one graceful shutdown and exit 0")
	if not ok:
		printerr(dedicated_test_host_log(host))
	stop_dedicated_test_host(host)
	if ok:
		ok = await _rejoin(port, args, edited)
	DirAccess.remove_absolute(path)
	if ok:
		print("PASS test_dedicated_world_restart: rejoined with %s" % edited)
	return 0 if ok else 1


func _join(scene: Node, port: int) -> Node2D:
	scene.add_player_joined(port)
	var world := scene.get_node("World")
	if await wait_until(
		func() -> bool:
			var peer := scene.multiplayer.get_unique_id()
			return scene.world_params != null and peer > 1 and world.has_node(str(peer)),
		10000
	):
		return world.get_node(str(scene.multiplayer.get_unique_id())) as Node2D
	printerr("FAIL dedicated_world_restart client did not receive a world and player")
	return null


func _edit(scene: Node, player: Node2D) -> Dictionary:
	var map := scene.get_node("World/worldMap") as TileMap
	var interaction := scene.get_node("World/Interaction") as Interaction
	var inventory := scene.get_node("Inventory") as Inventory
	var origin := map.local_to_map(map.to_local(player.global_position))
	var cuts: Array[Vector2i] = []
	var trees: Array[Vector2i] = []
	for y in range(-8, 9):
		for x in range(-8, 9):
			var cell := origin + Vector2i(x, y)
			if player.global_position.distance_to(interaction.cell_center(cell)) > 240.0:
				continue
			var type := InteractableCatalog.type_at(map.predict_cell(cell)[1])
			if type != null and type.id == "tree" and not map.has_cut(cell):
				trees.append(cell)
	for cell in trees.slice(0, 4):
		map.generate_chunk(map.map_to_local(cell))
		interaction.set_mode(Interaction.Mode.INTERACT)
		if (
			not interaction.start_chop(cell)
			or not await wait_until(func() -> bool: return not interaction.chopping(), 3000)
			or not map.has_cut(cell)
		):
			printerr("FAIL dedicated_world_restart expected a cut at %s" % cell)
			return {}
		cuts.append(cell)
		if BuildCosts.balance(inventory).x >= 4:
			break
	if cuts.is_empty() or BuildCosts.balance(inventory).x < 4:
		printerr("FAIL dedicated_world_restart expected cuts and wood, got %s" % [cuts])
		return {}
	var wall := _wall_target(map, interaction, player.global_position, origin)
	var requests := scene.get_node("World/StructureRequests") as StructureRequests
	if wall == NO_CELL or not requests.place(BuildCosts.WALL_BLOCK, [wall]):
		printerr("FAIL dedicated_world_restart could not request a wall at %s" % wall)
		return {}
	if not await wait_until(func() -> bool: return map.has_wall(wall), 3000):
		printerr("FAIL dedicated_world_restart expected a placed wall at %s" % wall)
		return {}
	return {"cut": cuts[0], "wall": wall}


func _wall_target(
	map: TileMap, interaction: Interaction, position: Vector2, origin: Vector2i
) -> Vector2i:
	var placer := ConstructionPlacer.new(map)
	for y in range(-3, 4):
		for x in range(-3, 4):
			var cell := origin + Vector2i(x, y)
			if (
				position.distance_to(interaction.cell_center(cell)) <= 80.0
				and not map.has_wall(cell)
				and not map.has_cut(cell)
				and placer.can_place_geometry(BuildCosts.WALL_BLOCK, [cell]).is_empty()
			):
				return cell
	return NO_CELL


func _has_autosave(path: String, edited: Dictionary) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var save: WorldSave = MapSave.load_world(path)["world"]
	if save == null:
		return false
	var cut: Vector2i = edited["cut"]
	var wall: Vector2i = edited["wall"]
	return (
		save.object_changes.get(WorldSave.chunk_key(cut), {}).has(WorldSave.cell_key(cut))
		and save.structures.get(WorldSave.chunk_key(wall), {}).has(WorldSave.cell_key(wall))
	)


func _rejoin(port: int, args: Array[String], edited: Dictionary) -> bool:
	var host := await ready_dedicated_test_host(port, "dedicated_world_restart reboot", "", args)
	if host.is_empty():
		return false
	var scene = mount_main_scene()
	var map := scene.get_node("World/worldMap") as TileMap
	var ok := (await _join(scene, port)) != null and await _wait_for_home_traders(scene)
	if ok:
		ok = await wait_until(
			func() -> bool: return map.has_cut(edited["cut"]) and map.has_wall(edited["wall"]), 4000
		)
	var seed: int = scene.world_params.altitude_seed if scene.world_params != null else 0
	ok = ok and seed == ALTITUDE_SEED
	if not ok:
		var expected := (
			"seed %s, cut at %s and wall at %s" % [ALTITUDE_SEED, edited["cut"], edited["wall"]]
		)
		var actual := (
			"seed %s, cut present %s and wall state %s"
			% [seed, map.has_cut(edited["cut"]), map.wall_state(edited["wall"])]
		)
		printerr(
			(
				"FAIL dedicated_world_restart expected %s. Got %s\n%s"
				% [expected, actual, dedicated_test_host_log(host)]
			)
		)
	await _close_client(scene)
	stop_dedicated_test_host(host)
	return ok


func _wait_for_home_traders(scene: Node) -> bool:
	var map := scene.get_node("World/worldMap") as TileMap
	var post := scene.get_node("World/Traders")
	var ok := await wait_until(
		func() -> bool:
			var merchants := post.get_children().filter(
				func(child: Node) -> bool: return child is Mob
			)
			var homes: Array[Vector2] = []
			for entry: Dictionary in map.placed_structures().values():
				if entry.get("start_castle", false):
					homes.append(map.map_to_local(entry.anchor + StartCastle.GATE_FRONT))
			if homes.size() != 2 or merchants.size() != 2:
				return false
			for gate in homes:
				if not merchants.any(
					func(mob: Mob) -> bool: return gate.distance_to(mob.position) <= 128.0
				):
					return false
			return true,
		4000
	)
	if not ok:
		printerr("FAIL dedicated_world_restart expected a trader at each starting castle")
	return ok


func _close_client(scene: Node) -> void:
	scene.session_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	scene.queue_free()
	await process_frame
