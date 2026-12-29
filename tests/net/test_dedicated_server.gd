extends "res://tests/helpers/dedicated_join_helpers.gd"
## Joining a dedicated server, and its params file.


func _test_dedicated_server_join() -> int:
	## Boot `-- --server` as a second headless process, join it through the
	## main scene's normal Join path, and check that the client gets the map
	## params and its own player, and that the host spawned no local player.
	print("-- test_dedicated_server_join")
	var timeout_ms := 30000
	await process_frame
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL dedicated_server_join found no free UDP port")
		return 1
	var host := await ready_dedicated_test_host(port, "dedicated_server_join")
	if host.is_empty():
		return 1
	var pid: int = host["pid"]
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var fail := 0
	var client_id := 0
	var world: Node = scene.get_node("World")
	if scene.get_path() != NodePath("/root/Flagoria"):
		printerr("FAIL dedicated_server_join scene at %s, not /root/Flagoria" % scene.get_path())
		fail += 1
	else:
		scene.add_player_joined(port)
		var budget := WaitBudget.new(timeout_ms)
		while budget.has_time() and OS.is_process_running(pid):
			client_id = scene.multiplayer.get_unique_id()
			var params_ok: bool = (
				scene.world_params != null and scene.world_params.altitude_seed != 0
			)
			if params_ok and world.has_node(str(client_id)):
				break
			await process_frame
		var params: MapGenParams = scene.world_params
		if not OS.is_process_running(pid):
			printerr("FAIL dedicated_server_join server process exited early")
			fail += 1
		elif params == null or params.altitude_seed == 0 or params.items_seed == 0:
			printerr(
				"FAIL dedicated_server_join no map params from server within %s ms" % timeout_ms
			)
			fail += 1
		elif not world.has_node(str(client_id)):
			printerr("FAIL dedicated_server_join server did not spawn player %s" % client_id)
			fail += 1
		elif world.has_node("1"):
			printerr("FAIL dedicated_server_join server spawned a local player")
			fail += 1

	stop_dedicated_test_host(host)
	scene.session_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	scene.queue_free()
	if fail == 0:
		print("PASS test_dedicated_server_join (client %s)" % client_id)
	return fail


func _test_dedicated_server_params_file() -> int:
	## `-- --server --params <file>` hosts the map in that save: a client that
	## joins gets exactly its params. The file is a byte copy of the save, the
	## shape of a mounted params file. A missing file stops the server with
	## exit 1 before it listens.
	print("-- test_dedicated_server_params_file")
	var fail := 0
	await process_frame
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL dedicated_server_params_file found no free UDP port")
		return 1
	var failed_host := start_dedicated_test_host(port, "user://no_such_save.json")
	var failed_pid: int = failed_host["pid"]
	var listened := await wait_for_dedicated_test_host(failed_host, port)
	var log_text := dedicated_test_host_log(failed_host)
	var code := OS.get_process_exit_code(failed_pid) if failed_pid > 0 else -1
	if listened or code != 1 or not "no map save" in log_text:
		printerr(
			(
				"FAIL dedicated_server_params_file missing file: ready=%s, exit=%s, log:\n%s"
				% [listened, code, log_text]
			)
		)
		fail += 1
	else:
		print(
			(
				"dedicated_server_params_file: host exited before listening; no Join attempted\n%s"
				% log_text
			)
		)
	stop_dedicated_test_host(failed_host)

	var params := MapGenParams.make_defaults()
	params.altitude_seed = 2201
	params.moisture_seed = 2202
	params.temperature_seed = 2203
	params.items_seed = 2204
	params.biome_seed = 2205
	params.water_max_alt = 0.125
	var scene = mount_main_scene()
	var map: TileMap = scene.get_node("World/worldMap")
	map.set_process(false)
	map.apply_map_params(params)
	var wall: Vector2i = map.resolve_player_spawn()
	var fixture := WorldSave.new(params)
	fixture.structures = {
		WorldSave.chunk_key(wall): {WorldSave.cell_key(wall): {"wall": "stone", "hp": 2}}
	}
	var key := Crypto.new().generate_rsa(2048)
	var key_path := "user://test_dedicated_server_params.key"
	key.save(key_path)
	scene.get_node("PlayerSessions").key_path_override = key_path
	var identity := key.save_to_string(true).sha256_text()
	fixture.client_progress[identity] = {"identity": identity, "wood": 17, "stone": 9}
	var saved := MapSave.save_world(fixture, "test_dedicated_server_params")
	if saved["error"] != "":
		printerr("FAIL dedicated_server_params_file save: %s" % saved["error"])
		return fail + 1
	# The docker params mount is this file copied somewhere else as bytes.
	var mounted := OS.get_user_data_dir().path_join(
		"flagoria_ds_params_%d.json" % OS.get_process_id()
	)
	var raw := FileAccess.get_file_as_bytes(saved["path"])
	var handle := FileAccess.open(mounted, FileAccess.WRITE)
	if handle == null or raw.size() < 2 or raw[0] != 0x1f or raw[1] != 0x8b:
		printerr("FAIL dedicated_server_params_file could not copy the gzip save to %s" % mounted)
		scene.queue_free()
		DirAccess.remove_absolute(key_path)
		DirAccess.remove_absolute(saved["path"])
		return fail + 1
	handle.store_buffer(raw)
	handle.close()
	var output_name := "test_dedicated_restart_%d" % port
	var host := await ready_dedicated_test_host(
		port, "dedicated_server_params_file", mounted, ["--save-as=" + output_name]
	)
	if host.is_empty():
		DirAccess.remove_absolute(saved["path"])
		DirAccess.remove_absolute(mounted)
		return fail + 1
	scene.add_player_joined(port)
	var inventory: Inventory = scene.get_node("Inventory")
	var restored := await wait_until(
		func() -> bool:
			return map.wall_hp(wall) == 2 and BuildCosts.balance(inventory) == Vector2i(17, 9),
		8000
	)
	if not restored:
		printerr(
			(
				"FAIL dedicated_server_params_file expected wall HP 2 and balance (17, 9), got %s and %s"
				% [map.wall_hp(wall), BuildCosts.balance(inventory)]
			)
		)
		fail += 1
	var got: MapGenParams = scene.world_params
	if got == null or got.to_dict() != params.to_dict():
		printerr(
			(
				"FAIL dedicated_server_params_file client got %s, want %s"
				% [got.to_dict() if got != null else null, params.to_dict()]
			)
		)
		fail += 1
	if not await _check_dedicated_capture(host["pid"], output_name, wall, identity):
		fail += 1
	stop_dedicated_test_host(host)
	scene.session_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	scene.queue_free()
	DirAccess.remove_absolute(saved["path"])
	DirAccess.remove_absolute(mounted)
	DirAccess.remove_absolute(key_path)
	if fail == 0:
		print("PASS test_dedicated_server_params_file")
	return fail


func _check_dedicated_capture(
	pid: int, output_name: String, wall: Vector2i, identity: String
) -> bool:
	var path := MapSave.path_for(output_name)
	var stopped := (
		OS.execute("kill", ["-TERM", str(pid)]) == 0
		and await wait_until(func() -> bool: return not OS.is_process_running(pid), 8000)
		and OS.get_process_exit_code(pid) == 0
	)
	var saved := MapSave.load_world(path)
	DirAccess.remove_absolute(path)
	var world: WorldSave = saved["world"]
	var ok := stopped and world != null
	if ok:
		var walls: Dictionary = world.structures.get(WorldSave.chunk_key(wall), {})
		var wall_state: Dictionary = walls.get(WorldSave.cell_key(wall), {})
		var progress: Dictionary = world.client_progress.get(identity, {})
		ok = wall_state.get("hp") == 2 and PlayerSave.balance_of(progress) == Vector2i(17, 9)
	if not ok:
		printerr(
			"FAIL dedicated_server_params_file shutdown save did not retain the restored state"
		)
	return ok


func _test_dedicated_server_save_path() -> int:
	print("-- test_dedicated_server_save_path")
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL dedicated_server_save_path found no free UDP port")
		return 1
	var scene = mount_main_scene()
	var map: TileMap = scene.get_node("World/worldMap")
	var params := MapGenParams.make_defaults()
	params.altitude_seed = 2201
	params.moisture_seed = 2202
	params.temperature_seed = 2203
	params.items_seed = 2204
	params.biome_seed = 2205
	map.apply_map_params(params)
	var wall: Vector2i = map.resolve_player_spawn()
	var fixture := WorldSave.new(params)
	fixture.structures = {
		WorldSave.chunk_key(wall): {WorldSave.cell_key(wall): {"wall": "stone", "hp": 2}}
	}
	var saved := MapSave.save_world(fixture, "test_dedicated_save_path_%d" % port)
	if saved["error"] != "":
		printerr("FAIL dedicated_server_save_path fixture: %s" % saved["error"])
		return 1
	var path: String = saved["path"]
	var temp := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	temp.store_string("interrupted write")
	temp.close()
	var args: Array[String] = ["--save-file=" + path]
	var host := await ready_dedicated_test_host(
		port, "dedicated_server_save_path", "user://unused_generation_params.json", args
	)
	var fail := 0
	if host.is_empty():
		fail += 1
	else:
		scene.add_player_joined(port)
		if not await wait_until(func() -> bool: return map.wall_hp(wall) == 2, 8000):
			printerr(
				"FAIL dedicated_server_save_path expected wall HP 2, got %s" % map.wall_hp(wall)
			)
			fail += 1
		stop_dedicated_test_host(host)
	scene.session_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	scene.queue_free()
	DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(path + ".tmp", path)
	var bad := start_dedicated_test_host(port, "", args)
	var listened := await wait_for_dedicated_test_host(bad, port)
	var log_text := dedicated_test_host_log(bad)
	if listened or OS.get_process_exit_code(bad["pid"]) != 1 or not "invalid JSON" in log_text:
		printerr("FAIL dedicated_server_save_path corrupt save must fail startup:\n%s" % log_text)
		fail += 1
	stop_dedicated_test_host(bad)
	DirAccess.remove_absolute(path)
	if fail == 0:
		print("PASS test_dedicated_server_save_path")
	return fail
