extends "res://tests/helpers/test_helpers.gd"
## Two clients play a seeded round using the CLI dedicated-server entry point.

const PROBE := "res://tests/dedicated_play_probe.gd"
const Startup := preload("res://tests/helpers/probe_startup.gd")
const STARTUP_MS := 20000
const WAIT_MS := 8000


func _test_dedicated_play_round() -> int:
	print("-- test_dedicated_play_round")
	var session := await _open_round()
	if session.is_empty():
		return 1
	var probes: Array[Dictionary] = session["probes"]
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	launch.call(session["server_args"])
	var ready := await Startup.wait_ready(
		probes[0], "dedicated_play_round", STARTUP_MS, process_frame
	)
	var ok := not ready.is_empty()
	if ok:
		launch.call([])
		launch.call([])
		ok = await wait_until(
			func() -> bool:
				return read.call(1).get("ready", false) and read.call(2).get("ready", false),
			STARTUP_MS
		)
		if not ok:
			printerr(
				(
					"FAIL dedicated play: client startup did not complete: A %s, B %s"
					% [read.call(1), read.call(2)]
				)
			)
	if ok:
		ok = await wait_until(
			func() -> bool: return _players_agree(read, [1, 2]) and _clients_see_plant(read),
			WAIT_MS
		)
		if not ok:
			printerr("FAIL dedicated play: the two clients did not load the initial round")
	if ok:
		ok = await _play_round(session)
	for i in probes.size():
		var row: Dictionary = read.call(i)
		if not row.get("errors", []).is_empty() or not row.get("error", "").is_empty():
			printerr("FAIL dedicated play peer %d: %s" % [i, row])
			ok = false
	await stop_probes(probes, 5000)
	_remove_dir(session["dir"])
	DirAccess.remove_absolute(session["save"])
	if ok:
		print("PASS test_dedicated_play_round: both clients and the server agree after reconnect")
	return int(not ok)


func _open_round() -> Dictionary:
	var scene := mount_main_scene()
	var map := scene.get_node("World/worldMap") as TileMap
	map.set_process(false)
	var params := MapGenParams.make_defaults()
	params.altitude_seed = 5
	params.moisture_seed = 6
	params.temperature_seed = 7
	params.items_seed = 8
	params.biome_seed = 9
	params.day_night_cycle = false
	map.apply_map_params(params)
	var spawn: Vector2i = map.resolve_player_spawn()
	var plant := _plant_near_spawn(map, spawn)
	var rate: float = root.get_node("GameSettings").mob_rate
	var mob := _mob_near_spawn(map, spawn, params.altitude_seed, rate)
	scene.queue_free()
	await process_frame
	var port := _free_udp_port()
	if plant.is_empty() or mob < 0 or port == 0:
		printerr("FAIL dedicated play fixture: plant %s, mob %d, port %d" % [plant, mob, port])
		return {}
	var unique := "dedicated_play_%d_%d" % [OS.get_process_id(), port]
	var saved := MapSave.save_map(params, "test_" + unique)
	if saved["error"] != "":
		printerr("FAIL dedicated play fixture save: %s" % saved["error"])
		return {}
	var dir := make_probe_dir(unique)
	var probes: Array[Dictionary] = []
	var launch := func(args: Array) -> void:
		var out := dir.path_join("p%d.json" % probes.size())
		var common := [
			"--port=%d" % port, "--plant=" + WorldSave.cell_key(plant[0]), "--mob=mob_%d" % mob
		]
		probes.append(spawn_probe(PROBE, out, common + args))
	return {
		"dir": dir,
		"save": saved["path"],
		"plant": WorldSave.cell_key(plant[0]),
		"yield": plant[1],
		"probes": probes,
		"launch": launch,
		"read": read_probe_at.bind(probes),
		"server_args":
		[
			"--server",
			"--params=" + ProjectSettings.globalize_path(saved["path"]),
			"--rate=%s" % rate
		],
	}


func _play_round(session: Dictionary) -> bool:
	var read: Callable = session["read"]
	var actor: int = int(read.call(1)["id"])
	var visitor: int = int(read.call(2)["id"])
	var plant: String = session["plant"]
	var yield_wood: int = session["yield"]
	var steps := [
		[1, "cut", func() -> bool: return _cut_agrees(read, plant, yield_wood)],
		[1, "hit", func() -> bool: return _combat_agrees(read)],
		[
			0,
			"fund:%d" % actor,
			func() -> bool: return read.call(1).get("balance") == [250.0 + yield_wood, 250.0]
		],
		[1, "bridge", func() -> bool: return _all_read(read, _bridge_built)],
		[1, "build", func() -> bool: return _all_read(read, _camp_placed.bind(actor))],
	]
	for row: Array in steps:
		if not await _run_step(session, row[0], row[1], row[2]):
			return false
	var stone: float = read.call(1)["balance"][1]
	steps = [
		[0, "produce", _payout_agrees.bind(read, stone)],
		[1, "train", func() -> bool: return _all_read(read, _soldier_owned.bind(actor, "follow"))],
		[1, "hold", func() -> bool: return _all_read(read, _soldier_owned.bind(actor, "hold"))],
		[1, "retreat", func() -> bool: return true],
		[2, "capture", func() -> bool: return _all_read(read, _tower_owned.bind(visitor))],
		[1, "demolish", func() -> bool: return _all_read(read, _wall_removed)],
		[1, "home", func() -> bool: return true],
	]
	for row: Array in steps:
		if not await _run_step(session, row[0], row[1], row[2]):
			return false
	return await _reconnect_and_compare(session, actor, visitor)


func _reconnect_and_compare(session: Dictionary, actor: int, visitor: int) -> bool:
	var read: Callable = session["read"]
	var launch: Callable = session["launch"]
	var old := str(actor)
	var position: Array = read.call(0)["peers"][old]
	var balance: Array = read.call(0)["host_balances"][old]
	var before: Dictionary = read.call(0)["digest"]
	var first: Dictionary = session["probes"][1]
	if read.call(1)["balance"] != balance:
		printerr("FAIL dedicated play inventory differed before reconnect")
		return false
	if not _send_step(session, 1, "leave"):
		return false
	if not await wait_until(
		func() -> bool:
			return (
				not OS.is_process_running(first["pid"])
				and not read.call(0).get("peers", {}).has(old)
			),
		WAIT_MS
	):
		printerr("FAIL dedicated play original client stayed connected")
		return false
	first["pid"] = -1
	launch.call(["--profile=" + first["out"] + ".key"])
	if await wait_until(
		func() -> bool:
			var returning: Dictionary = read.call(3)
			var peer := int(returning.get("id", 0))
			if not _players_agree(read, [2, 3]) or peer == actor:
				return false
			var host: Dictionary = read.call(0)
			return (
				returning.get("position") == position
				and returning.get("balance") == balance
				and host.get("host_balances", {}).get(str(peer)) == balance
				and _soldier_owned(host, peer, "hold")
				and _tower_owned(host, visitor)
				and _bridge_built(host)
				and _wall_removed(host)
				and (
					JSON.stringify(host["digest"])
					== JSON.stringify(_restored_digest(before, actor, peer))
				)
				and JSON.stringify(host["digest"]) == JSON.stringify(read.call(2)["digest"])
				and JSON.stringify(host["digest"]) == JSON.stringify(returning["digest"])
			),
		WAIT_MS
	):
		return true
	printerr(
		(
			"FAIL dedicated play reconnect: server %s, observer %s, returning %s"
			% [read.call(0), read.call(2), read.call(3)]
		)
	)
	return false


func _restored_digest(before: Dictionary, old: int, renewed: int) -> Dictionary:
	var after := before.duplicate(true)
	for feature in ["buildings", "soldiers"]:
		for row: Array in after[feature]:
			if row[1] == old:
				row[1] = float(renewed)
		after[feature].sort_custom(
			func(a: Variant, b: Variant) -> bool: return JSON.stringify(a) < JSON.stringify(b)
		)
	return after


func _run_step(session: Dictionary, index: int, step: String, agreed: Callable) -> bool:
	var read: Callable = session["read"]
	var sent := _send_step(session, index, step)
	var complete: bool = (
		sent
		and await wait_until(
			func() -> bool:
				var snapshot: Dictionary = read.call(index)
				return (
					not snapshot.get("error", "").is_empty()
					or (snapshot.get("step") == step and agreed.call())
				),
			WAIT_MS
		)
		and read.call(index).get("error", "").is_empty()
	)
	if complete:
		print("  dedicated play: %s agreed" % step.get_slice(":", 0))
	else:
		printerr(
			(
				"FAIL dedicated play step %s: server %s, A %s, B %s"
				% [step, read.call(0), read.call(1), read.call(2)]
			)
		)
	return complete


func _send_step(session: Dictionary, index: int, step: String) -> bool:
	return publish_probe_command(session["probes"][index]["out"] + ".round", step)


func _players_agree(read: Callable, indexes: Array) -> bool:
	var ids: Array[String] = []
	for index in indexes:
		var row: Dictionary = read.call(index)
		if not row.get("ready", false) or int(row.get("id", 0)) <= 1:
			return false
		ids.append(row["id"])
	ids.sort()
	if ids[0] == ids[1]:
		return false
	for index in [0] + indexes:
		var peers: Array = read.call(index).get("peers", {}).keys()
		peers.sort()
		if peers != ids:
			return false
	return true


func _all_read(read: Callable, agrees: Callable) -> bool:
	return [0, 1, 2].all(func(index: int) -> bool: return agrees.call(read.call(index)))


func _clients_see_plant(read: Callable) -> bool:
	return [1, 2].all(func(index: int) -> bool: return read.call(index).get("plant_visible", false))


func _cut_agrees(read: Callable, plant: String, yield_wood: int) -> bool:
	return (
		read.call(1).get("balance") == [float(yield_wood), 0.0]
		and read.call(2).get("balance") == [0.0, 0.0]
		and [1, 2].all(
			func(index: int) -> bool: return read.call(index).get("stump_visible", false)
		)
		and _all_read(
			read, func(row: Dictionary) -> bool: return row.get("digest", {}).get("cuts") == [plant]
		)
	)


func _payout_agrees(read: Callable, previous: float) -> bool:
	return read.call(1)["balance"][1] == previous + 1.0 and read.call(2)["balance"] == [0.0, 0.0]


func _combat_agrees(read: Callable) -> bool:
	if not _all_read(
		read,
		func(row: Dictionary) -> bool: return not row.get("digest", {}).get("mob_present", true)
	):
		return false
	for index in [1, 2]:
		var states: Array = read.call(index).get("mob_states", [])
		if not (float(Mob.State.HURT) in states and float(Mob.State.DYING) in states):
			return false
	return true


func _camp_placed(row: Dictionary, owner: int) -> bool:
	var digest: Dictionary = row.get("digest", {})
	var kinds := []
	for building: Array in digest.get("buildings", []):
		if int(building[1]) == owner:
			kinds.append(building[0])
	return (
		["tower_wood", "mine", "barracks"].all(func(kind: String) -> bool: return kind in kinds)
		and digest.get("production", []).size() == 1
		and digest["production"][0][2]
		and digest.get("walls", []).size() == 1
	)


func _bridge_built(row: Dictionary) -> bool:
	var cells: Array = row.get("digest", {}).get("planks", []).map(
		func(piece: Array) -> Array: return piece.slice(0, 2)
	)
	return cells == [[3.0, -8.0], [4.0, -8.0]]


func _soldier_owned(row: Dictionary, owner: int, order: String) -> bool:
	var soldiers: Array = row.get("digest", {}).get("soldiers", [])
	return soldiers.size() == 1 and int(soldiers[0][1]) == owner and soldiers[0][2] == order


func _tower_owned(row: Dictionary, owner: int) -> bool:
	var towers: Array = row.get("digest", {}).get("towers", [])
	return towers.size() == 1 and int(towers[0][1]) == owner


func _wall_removed(row: Dictionary) -> bool:
	return row.get("digest", {}).get("walls", [true]).is_empty()


func _plant_near_spawn(map: TileMap, spawn: Vector2i) -> Array:
	var yields := {"tree": 3, "pine": 3, "bush": 1}
	for ring in range(1, 12):
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var cell := spawn + Vector2i(x, y)
				var plant := InteractableCatalog.type_at(map.predict_cell(cell)[1])
				if plant != null and yields.has(plant.id):
					return [cell, yields[plant.id]]
	return []


func _mob_near_spawn(map: TileMap, spawn: Vector2i, seed_value: int, rate: float) -> int:
	var plan: Array = MobSpawner.plan(map, spawn, seed_value, rate)
	var nearest := -1
	var distance := 15
	for i in plan.size():
		var cell: Vector2i = plan[i]["cell"]
		var next := maxi(absi(cell.x - spawn.x), absi(cell.y - spawn.y))
		if next < distance:
			distance = next
			nearest = i
	return nearest
