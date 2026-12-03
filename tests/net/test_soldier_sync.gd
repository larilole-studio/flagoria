extends "res://tests/helpers/test_helpers.gd"
## Barracks soldier training sync between peers and a late joiner (#888).

const PROBE := "res://tests/soldier_sync_probe.gd"
const SEED := 11


func _test_soldier_train_two_players() -> int:
	print("-- test_soldier_train_two_players")
	var session := _open()
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	var stage := "host ready"
	var ok := await wait_until(func() -> bool: return read.call(0).get("ready", false), 10000)
	var host_balance: Array = read.call(0).get("balance", [])
	if ok:
		stage = "client trained at the cap"
		launch.call(false, "place")
		ok = await wait_until(_trained.bind(read, host_balance), 20000)
	var soldiers: Array = read.call(0).get("soldiers", [])
	if ok:
		stage = "late join snapshot"
		launch.call(false, "watch")
		ok = await wait_until(_barracks_state_agrees.bind(read, 1, soldiers), 10000)
	var command: String = session["outs"][0] + ".step"
	if ok:
		stage = "soldier survives host destruction of the barracks"
		ok = (
			publish_probe_command(command, "destroy")
			and await wait_until(_barracks_state_agrees.bind(read, 0, soldiers), 5000)
		)
	if ok:
		stage = "host kills soldier and all peers despawn it"
		ok = (
			publish_probe_command(command, "kill")
			and await wait_until(_barracks_state_agrees.bind(read, 0, []), 5000)
		)
	for i in session["outs"].size():
		var peer: Dictionary = read.call(i)
		if not peer.get("errors", []).is_empty() or peer.get("place_error", "") != "":
			ok = false
	if not ok:
		for i in session["outs"].size():
			printerr("FAIL soldier_train_two_players: %s peer %d %s" % [stage, i, read.call(i)])
	await _close(session)
	if ok:
		print("PASS test_soldier_train_two_players")
	return 0 if ok else 1


func _barracks_state_agrees(read: Callable, barracks: int, soldiers: Array) -> bool:
	for i in 3:
		var peer: Dictionary = read.call(i)
		if (
			not peer.get("ready", false)
			or peer.get("barracks") != barracks
			or peer.get("soldiers") != soldiers
		):
			return false
	return true


func _test_soldier_move_two_players() -> int:
	print("-- test_soldier_move_two_players")
	var session := _open("move")
	if session.is_empty():
		return 1
	var read: Callable = session["read"]
	var launch: Callable = session["launch"]
	var wait_for: Callable = session["wait_for"]
	var ok: bool = await wait_for.call(
		func() -> bool: return read.call(0).get("ready", false), 15000
	)
	if ok:
		launch.call(false, "move")
		ok = await wait_for.call(func() -> bool: return _move_agrees(read, 1), 15000)
	if ok:
		launch.call(false, "watch")
		ok = await wait_for.call(func() -> bool: return _move_agrees(read, 2), 15000)
	var fail := 0
	for i in session["outs"].size():
		if not read.call(i).get("errors", []).is_empty():
			ok = false
	if not ok:
		printerr(
			(
				"FAIL soldier_move_two_players: host %s client %s late %s"
				% [read.call(0), read.call(1), read.call(2) if session["outs"].size() > 2 else {}]
			)
		)
		fail = 1
	await _close(session)
	if fail == 0:
		print("PASS test_soldier_move_two_players")
	return fail


func _move_agrees(read: Callable, other: int) -> bool:
	var host: Dictionary = read.call(0).get("command", {})
	var client: Dictionary = read.call(other).get("command", {})
	var issued: Array = read.call(1).get("issued", [])
	var owner: int = int(read.call(1).get("id", "0"))
	if (
		not host.get("saw_move", false)
		or not read.call(1).get("command", {}).get("saw_move", false)
	):
		return false
	var row: Array = host.get("row", [])
	return (
		row.size() == 4
		and issued.size() == 2
		and int(row[0]) == owner
		and row[1] == "hold"
		and row[3] == issued
		and row[2] == row[3]
		and row == client.get("row", [])
	)


func _trained(read: Callable, host_balance: Array) -> bool:
	var host: Dictionary = read.call(0)
	var client: Dictionary = read.call(1)
	var builder: String = client.get("id", "0")
	var charges: Dictionary = host.get("issued_charges", {})
	var rows: Array = host.get("soldiers", [])
	return (
		client.get("training_complete", false)
		and client.get("training_charge") == [8.0, 5.0]
		# The host ledger includes the 20 wood and 10 stone spent on construction.
		and charges == {builder: [28.0, 15.0]}
		and host.get("balance") == host_balance
		and host.get("pending_jobs") == 0
		and rows.size() == 1
		and int(rows[0][1]) == int(builder)
		and rows == client.get("soldiers")
	)


func _open(mode := "place") -> Dictionary:
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL soldier sync found no free UDP port")
		return {}
	var dir := make_probe_dir("soldier_sync_%d_%d" % [OS.get_process_id(), port])
	var params := _spawn_params(SEED, 0.0)
	var world := WorldSave.new(params)
	world.tuning_overrides = {"soldiers.training_stone": 5}
	if mode == "place":
		world.tuning_overrides["soldiers.cap_per_barracks"] = 1
	var saved := MapSave.save_world(world, "test_soldier_sync_%d_%d" % [OS.get_process_id(), port])
	if saved["error"] != "":
		printerr("FAIL soldier sync could not save the map: %s" % saved["error"])
		return {}
	var outs: Array[String] = []
	var probes: Array[Dictionary] = []
	var launch := func(as_host: bool, peer_mode: String) -> void:
		outs.append(dir.path_join("p%d.json" % outs.size()))
		var args: Array = ["--port=%d" % port, "--mode=" + peer_mode]
		if as_host:
			args.append("--host")
			args.append("--save=" + ProjectSettings.globalize_path(saved["path"]))
		probes.append(spawn_probe(PROBE, outs[-1], args))
	var read := read_probe_at.bind(probes)
	var wait_for := wait_until
	launch.call(true, mode)
	return {
		"dir": dir,
		"outs": outs,
		"probes": probes,
		"saved": saved["path"],
		"launch": launch,
		"read": read,
		"wait_for": wait_for,
	}


func _close(session: Dictionary) -> void:
	if session.is_empty():
		return
	await stop_probes(session["probes"], 10000)
	_remove_dir(session["dir"])
	DirAccess.remove_absolute(session["saved"])


func _test_soldier_formation_two_players() -> int:
	print("-- test_soldier_formation_two_players")
	var session := _open("formation")
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	launch.call(false, "watch")
	var ok := await wait_until(_formation_agrees.bind(read, 2), 18000)
	if ok:
		launch.call(false, "watch")
		ok = await wait_until(_formation_agrees.bind(read, 3), 18000)
	if not ok:
		for i in session["outs"].size():
			printerr("FAIL soldier_formation_two_players: peer %d %s" % [i, read.call(i)])
	await _close(session)
	if ok:
		print("PASS test_soldier_formation_two_players")
	return 0 if ok else 1


func _formation_agrees(read: Callable, count: int) -> bool:
	for i in count:
		var peer: Dictionary = read.call(i)
		if not peer.get("ready", false) or not peer.get("errors", []).is_empty():
			return false
		if peer.get("formation_counts", []) != [5.0]:
			return false
	return true
