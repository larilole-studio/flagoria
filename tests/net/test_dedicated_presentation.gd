extends "res://tests/helpers/dedicated_join_helpers.gd"
## Dedicated hosts skip client presentation. Clients keep chart, bomb and city drawing.

const PROBE := "res://tests/dedicated_presentation_probe.gd"
const STARTUP_MS := 20000
const SYNC_MS := 8000


func _test_dedicated_client_presentation() -> int:
	## Time cost: about 1 s in tools/verify.sh.
	print("-- test_dedicated_client_presentation")
	var fail := 0
	var client := mount_main_scene()
	await process_frame
	var client_chart: MapChart = client.get_node("CanvasLayer1/MapChart")
	var client_parchment: ParchmentMap = client.get_node("CanvasLayer1/ParchmentMap")
	if not client_chart.is_physics_processing() or not client_parchment.is_processing():
		printerr("FAIL dedicated_client_presentation: a local scene stopped chart or parchment")
		fail += 1
	client.queue_free()
	await process_frame

	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL dedicated_client_presentation found no free UDP port")
		return fail + 1
	var scene := mount_main_scene()
	if scene.start_dedicated_server(port, _spawn_params(11, 0.0)) != OK:
		printerr("FAIL dedicated_client_presentation could not boot the dedicated host")
		scene.queue_free()
		return fail + 1
	var chart: MapChart = scene.get_node("CanvasLayer1/MapChart")
	var parchment: ParchmentMap = scene.get_node("CanvasLayer1/ParchmentMap")
	var bombs := scene.get_node("World/BombThrows") as BombThrows
	var cities := scene.get_node("World/Cities") as Cities
	if chart.is_physics_processing() or parchment.is_processing():
		printerr("FAIL dedicated_client_presentation: chart ticks or parchment updates still run")
		fail += 1
	if bombs.presentation or cities.presentation:
		printerr("FAIL dedicated_client_presentation: bomb or city presentation stayed on")
		fail += 1
	if not bombs.is_processing() or not cities.is_physics_processing():
		printerr("FAIL dedicated_client_presentation: host bomb or city simulation stopped")
		fail += 1
	var full := PackedByteArray()
	full.resize(ExploredMap.CHUNK_BYTES)
	full.fill(255)
	chart.restore_chart({Vector2i.ZERO: full})
	if chart.explored.explored_count() != ExploredMap.CHUNK * ExploredMap.CHUNK:
		printerr("FAIL dedicated_client_presentation: saved exploration did not restore")
		fail += 1
	bombs.show_throw(1, Vector2.ZERO, Vector2(16, 0), 0.2, 40.0)
	await process_frame
	await process_frame
	var bomb_draws := bombs.draws
	var city_draws := cities.draws
	cities.tick()
	for _i in 20:
		await physics_frame
		await process_frame
	if bombs.draws != bomb_draws or cities.draws != city_draws:
		printerr(
			(
				"FAIL dedicated_client_presentation: redraws ran bomb %s→%s city %s→%s"
				% [bomb_draws, bombs.draws, city_draws, cities.draws]
			)
		)
		fail += 1
	if not bombs.has_phase(BombThrows.Phase.FLIGHT):
		printerr("FAIL dedicated_client_presentation: host bomb phases stopped")
		fail += 1
	scene.session_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_dedicated_client_presentation")
	return fail


func _test_dedicated_presentation_peers() -> int:
	## Time cost: about 20 s per stress run.
	print("-- test_dedicated_presentation_peers")
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL dedicated_presentation_peers found no free UDP port")
		return 1
	var dir := make_probe_dir("dedicated_presentation_%d_%d" % [OS.get_process_id(), port])
	var save_path := dir.path_join("world.save")
	var probes: Array[Dictionary] = []
	var launch := func(args: Array) -> void:
		var out := dir.path_join("p%d.json" % probes.size())
		probes.append(spawn_probe(PROBE, out, ["--port=%d" % port] + args))
	var read := read_probe_at.bind(probes)
	launch.call(["--dedicated"])
	launch.call(["--profile=" + dir.path_join("a.key"), "--name=Alpha"])
	launch.call(["--profile=" + dir.path_join("b.key"), "--name=Bravo"])
	var fail := 0
	var joined := await wait_until(
		func() -> bool:
			return (
				str(read.call(1).get("id", "")) != ""
				and str(read.call(2).get("id", "")) != ""
				and int(read.call(0).get("players", 0)) == 2
			),
		STARTUP_MS
	)
	if not joined:
		printerr("FAIL dedicated_presentation_peers: clients did not join")
		fail = 1
	elif not _host_skips_presentation(read.call(0)):
		printerr(
			"FAIL dedicated_presentation_peers: host still ran presentation %s" % [read.call(0)]
		)
		fail = 1
	elif (
		not _client_keeps_presentation(read.call(1)) or not _client_keeps_presentation(read.call(2))
	):
		printerr(
			(
				"FAIL dedicated_presentation_peers: a client lost presentation %s %s"
				% [read.call(1), read.call(2)]
			)
		)
		fail = 1
	if fail == 0:
		if not publish_probe_command(probes[1]["out"] + ".walk", "ui_right"):
			fail = 1
		elif not await wait_until(
			func() -> bool: return int(read.call(1).get("explored", 0)) > 0, SYNC_MS
		):
			printerr("FAIL dedicated_presentation_peers: client chart did not reveal ground")
			fail = 1
		DirAccess.remove_absolute(probes[1]["out"] + ".walk")
	if fail == 0:
		if not publish_probe_command(probes[1]["out"] + ".fire", "throw"):
			fail = 1
		elif not await wait_until(
			func() -> bool:
				return (
					str(read.call(1).get("bomb_phase", "")) != ""
					and str(read.call(2).get("bomb_phase", "")) != ""
				),
			SYNC_MS
		):
			printerr("FAIL dedicated_presentation_peers: clients did not show the bomb")
			fail = 1
	if (
		fail == 0
		and (
			not bool(read.call(1).get("city_ticking", false))
			or not bool(read.call(2).get("city_ticking", false))
		)
	):
		printerr("FAIL dedicated_presentation_peers: clients stopped city simulation")
		fail = 1
	var witness: Array = read.call(1).get("witness", [])
	if fail == 0 and witness.size() != 2:
		printerr("FAIL dedicated_presentation_peers: client chart had no witness cell")
		fail = 1
	if fail == 0:
		if not publish_probe_command(probes[0]["out"] + ".checkpoint", save_path):
			fail = 1
		elif not await wait_until(
			func() -> bool: return FileAccess.file_exists(save_path), SYNC_MS
		):
			printerr("FAIL dedicated_presentation_peers: host did not save exploration")
			fail = 1
	await stop_probes(probes, 8000)
	if fail == 0:
		fail = await _rejoin_after_restart(port, dir, save_path, witness)
	_remove_dir(dir)
	if fail == 0:
		print("PASS test_dedicated_presentation_peers")
	return fail


func _rejoin_after_restart(port: int, dir: String, save_path: String, witness: Array) -> int:
	var probes: Array[Dictionary] = []
	var launch := func(args: Array) -> void:
		var out := dir.path_join("r%d.json" % probes.size())
		probes.append(spawn_probe(PROBE, out, ["--port=%d" % port] + args))
	var read := read_probe_at.bind(probes)
	launch.call(["--dedicated", "--load-world=" + save_path])
	(
		launch
		. call(
			[
				"--profile=" + dir.path_join("a.key"),
				"--name=Alpha",
				"--fog-witness=%d,%d" % [int(witness[0]), int(witness[1])],
			]
		)
	)
	launch.call(["--profile=" + dir.path_join("b.key"), "--name=Bravo"])
	var ok := await wait_until(
		func() -> bool:
			return (
				int(read.call(0).get("players", 0)) == 2
				and bool(read.call(1).get("witness_charted", false))
				and _client_keeps_presentation(read.call(1))
				and _client_keeps_presentation(read.call(2))
				and _host_skips_presentation(read.call(0))
			),
		STARTUP_MS
	)
	if not ok:
		printerr(
			(
				"FAIL dedicated_presentation_peers: restart lost exploration or presentation %s %s"
				% [read.call(0), read.call(1)]
			)
		)
	await stop_probes(probes, 8000)
	return 0 if ok else 1


func _host_skips_presentation(state: Dictionary) -> bool:
	return (
		state.get("chart_ticking") == false
		and state.get("parchment_updating") == false
		and state.get("bomb_presentation") == false
		and state.get("city_presentation") == false
		and state.get("bomb_processing") == true
		and state.get("city_ticking") == true
	)


func _client_keeps_presentation(state: Dictionary) -> bool:
	return (
		state.get("chart_ticking") == true
		and state.get("parchment_updating") == true
		and state.get("bomb_presentation") == true
		and state.get("city_presentation") == true
	)
