extends "res://tests/helpers/test_helpers.gd"
## Barracks soldier training sync between peers and a late joiner (#888).

const ProbeStartup = preload("res://tests/helpers/probe_startup.gd")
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
		stage = "soldiers survive host destruction of the barracks"
		ok = (
			publish_probe_command(command, "destroy")
			and await wait_until(_barracks_state_agrees.bind(read, 0, soldiers), 5000)
		)
	if ok:
		stage = "host kills soldiers and all peers despawn them"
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
	var probes: Array[Dictionary] = session["probes"]
	var host := await ProbeStartup.wait_ready(
		probes[0], "soldier_move_two_players", 20000, process_frame
	)
	var ok := not host.is_empty()
	if ok:
		launch.call(false, "move")
		ok = await wait_until(func() -> bool: return _move_agrees(read, 1), 15000)
	if ok:
		launch.call(false, "watch")
		ok = await wait_until(func() -> bool: return _move_agrees(read, 2), 15000)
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
	var armoured_recruit := func(row: Array) -> bool:
		return int(row[1]) == int(builder) and row.slice(2) == [10.0, true]
	return (
		client.get("training_complete", false)
		and client.get("training_charge") == [40.0, 25.0]
		# The host ledger includes the construction, training and the one-time armour charge.
		and charges == {builder: [82.0, 69.0]}
		and host.get("balance") == host_balance
		and host.get("pending_jobs") == 0
		and rows.size() == 5
		and rows.all(armoured_recruit)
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
		world.tuning_overrides["soldiers.cap_per_barracks"] = 6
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
	launch.call(true, mode)
	return {
		"dir": dir,
		"outs": outs,
		"probes": probes,
		"saved": saved["path"],
		"launch": launch,
		"read": read,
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


func _test_soldier_orders_two_players() -> int:
	print("-- test_soldier_orders_two_players")
	var session := _open("orders")
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	launch.call(false, "orders")
	var stage := "client troop spawned"
	var ok := await wait_until(func() -> bool: return _orders_agree(read, 2, "hold"), 12000)
	var start := _order_position(read, 0)
	if ok:
		launch.call(false, "orders_observer")
		ok = await wait_until(func() -> bool: return _orders_agree(read, 3, "hold"), 10000)
	if ok:
		stage = "enemy replicated"
		ok = await _order_step(
			session,
			0,
			"enemy",
			func() -> bool:
				return [0, 1, 2].all(
					func(i: int) -> bool: return _orders_at(read, i).get("enemy_alive", false)
				)
		)
	if ok:
		stage = "Attack moved, struck, and stopped on all peers"
		ok = await _order_step(session, 1, "attack", _attack_agrees.bind(read, start))
	var attack_end := _order_position(read, 0)
	if ok:
		stage = "Guard reached the post on all peers"
		ok = await _order_step(
			session,
			1,
			"guard",
			func() -> bool:
				return (
					_orders_arrived(read, "guard")
					and _order_position(read, 0).distance_to(attack_end) > 32.0
				)
		)
	var guard_end := _order_position(read, 0)
	if ok:
		stage = "foreign orders rejected after reliable round trip"
		ok = await _order_step(
			session,
			2,
			"foreign",
			_guard_unchanged.bind(read, guard_end, 2, {"1": false, "2": false})
		)
	if ok:
		stage = "invalid targets and order rejected after reliable round trip"
		ok = await _order_step(
			session,
			1,
			"invalid",
			_guard_unchanged.bind(
				read, guard_end, 1, {"1": false, "2": false, "3": false, "4": false}
			)
		)
	if ok:
		stage = "Regroup reached the client on all peers"
		ok = await _order_step(session, 1, "regroup", _regroup_agrees.bind(read, guard_end))
	if ok:
		stage = "client Follow switched to explicit Hold"
		ok = await _order_step(
			session, 1, "follow", func() -> bool: return _orders_agree(read, 3, "follow")
		)
		if ok:
			ok = await _order_step(
				session, 1, "hold", func() -> bool: return _orders_agree(read, 3, "hold")
			)
	if ok:
		stage = "late join sees the client Hold position"
		var held := _order_position(read, 0)
		launch.call(false, "watch")
		ok = await wait_until(
			func() -> bool:
				return (
					_orders_agree(read, 4, "hold")
					and _order_position(read, 3).distance_to(held) <= 1.0
				),
			10000
		)
		if ok:
			print("  late join Hold at %s" % _order_position(read, 3))
	if ok:
		stage = "host rejects order with no owned troops"
		ok = _orders_at(read, 0).get("empty_order_rejected", false)
	for i in session["outs"].size():
		var peer: Dictionary = read.call(i)
		if not peer.get("errors", []).is_empty() or not peer.get("place_error", "").is_empty():
			ok = false
	if not ok:
		for i in session["outs"].size():
			printerr("FAIL soldier_orders_two_players: %s peer %d %s" % [stage, i, read.call(i)])
	await _close(session)
	if ok:
		print("PASS test_soldier_orders_two_players")
	return 0 if ok else 1


func _guard_unchanged(read: Callable, at: Vector2, peer: int, results: Dictionary) -> bool:
	return (
		_orders_at(read, peer).get("results") == results
		and _orders_arrived(read, "guard")
		and _order_position(read, 0).distance_to(at) <= 1.0
	)


func _attack_agrees(read: Callable, start: Vector2) -> bool:
	if not _orders_agree(read, 3, "hold") or _order_position(read, 0).distance_to(start) <= 32.0:
		return false
	for i in 3:
		var row := _orders_at(read, i)
		if (
			row.get("attacks", 0) < 1
			or row.get("enemy_alive", true)
			or not row["seen"].has("attack")
		):
			return false
	return true


func _regroup_agrees(read: Callable, guard_end: Vector2) -> bool:
	if not _orders_arrived(read, "hold"):
		return false
	var pos := _order_position(read, 0)
	var client := str(read.call(1).get("id", ""))
	var owner_pos := _order_vector(read.call(0).get("peers", {}).get(client, []))
	return (
		pos.distance_to(guard_end) > 16.0
		and pos.distance_to(owner_pos) <= 24.0
		and [0, 1, 2].all(func(i: int) -> bool: return _orders_at(read, i)["seen"].has("regroup"))
	)


func _order_step(session: Dictionary, peer: int, command: String, agreed: Callable) -> bool:
	var read: Callable = session["read"]
	if not publish_probe_command(session["outs"][peer] + ".step", command):
		return false
	var ok := await wait_until(
		func() -> bool: return _orders_at(read, peer).get("step") == command and agreed.call(), 9000
	)
	if ok:
		var row := _orders_at(read, 0)
		print(
			(
				"  %s %s at %s, replies %s"
				% [command, row["order"], row["pos"], _orders_at(read, peer)["results"]]
			)
		)
	return ok


func _orders_agree(read: Callable, count: int, order: String) -> bool:
	var owner := int(read.call(1).get("id", "0"))
	var at := _order_position(read, 0)
	for i in count:
		var peer: Dictionary = read.call(i)
		var row: Dictionary = peer.get("orders", {})
		if not peer.get("ready", false) or row.get("owner") != owner or row.get("order") != order:
			return false
		if _order_position(read, i).distance_to(at) > 1.0:
			return false
	return true


func _orders_arrived(read: Callable, order: String) -> bool:
	if not _orders_agree(read, 3, order):
		return false
	for i in 3:
		if _order_position(read, i).distance_to(_order_vector(_orders_at(read, i)["target"])) > 1.0:
			return false
	return true


func _orders_at(read: Callable, peer: int) -> Dictionary:
	return read.call(peer).get("orders", {})


func _order_position(read: Callable, peer: int) -> Vector2:
	return _order_vector(_orders_at(read, peer).get("pos", []))


func _order_vector(values: Array) -> Vector2:
	return Vector2(values[0], values[1]) if values.size() == 2 else Vector2.INF
