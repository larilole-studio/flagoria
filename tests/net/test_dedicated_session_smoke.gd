extends "res://tests/helpers/test_helpers.gd"

const PROBE := "res://tests/late_join_probe.gd"
const STARTUP_MS := 35000
const SYNC_MS := 8000
const MOVE_DISTANCE := 4.0
const RETURNING_NAME := "--name=Returning Player"


func _test_dedicated_session_smoke() -> int:
	print("-- test_dedicated_session_smoke")
	return (
		await _check_unplanned_home_respawns()
		+ await _run_session(false)
		+ await _run_session(true)
	)


func _test_dedicated_home_capacity_wide() -> int:
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL dedicated home capacity: no free port")
		return 1
	var dir := make_probe_dir("dedicated_home_capacity_%d" % port)
	var args := ["--port=%d" % port, "--report-homes"]
	var probes: Array[Dictionary] = [
		spawn_probe(PROBE, dir.path_join("p0.json"), args + ["--dedicated", "--players=8"]),
	]
	var read := read_probe_at.bind(probes)
	var ok := await wait_until(
		func() -> bool: return read.call(0).get("unclaimed_homes", 0) == 8, STARTUP_MS
	)
	var clients: Array = []
	# Each admitted identity stays connected, so the final roster proves all seats are usable.
	for index in range(1, 9):
		if not ok:
			break
		var out := dir.path_join("p%d.json" % index)
		var profile := dir.path_join("player%d.key" % index)
		probes.append(spawn_probe(PROBE, out, args + ["--profile=" + profile]))
		clients.append(index)
		ok = await wait_until(_roster_agrees.bind(read, clients), SYNC_MS)
	if ok:
		ok = await wait_until(
			func() -> bool:
				var host: Dictionary = read.call(0)
				var homes: Dictionary = host.get("homes", {})
				return (
					homes.size() == 8
					and homes.has_all(host.get("players", {}).keys())
					and host.get("castle_owners", {}).size() == 8
					and host.get("unclaimed_homes", -1) == 0
				),
			SYNC_MS
		)
	for index in probes.size():
		if not read.call(index).get("errors", []).is_empty():
			ok = false
	if not ok:
		printerr("FAIL dedicated home capacity: eight identities need eight occupied homes")
		for index in probes.size():
			printerr("dedicated home capacity peer %d: %s" % [index, read.call(index)])
	await stop_probes(probes, 5000)
	_remove_dir(dir)
	if ok:
		print("PASS dedicated home capacity (8 seats)")
	return int(not ok)


func _check_unplanned_home_respawns() -> int:
	var port := _free_tcp_port()
	if port == 0:
		return 1
	var dir := make_probe_dir("home_respawns_%d" % port)
	var args := ["--port=%d" % port, "--websocket", "--report-homes"]
	var probes: Array[Dictionary] = []
	var launch := func(extra: Array) -> void:
		var out := dir.path_join("p%d.json" % probes.size())
		probes.append(spawn_probe(PROBE, out, args + extra))
	var read := read_probe_at.bind(probes)
	var returning := "--profile=" + dir.path_join("returning.key")
	launch.call(["--dedicated"])
	launch.call(["--profile=" + dir.path_join("observer.key")])
	var ok := await wait_until(_roster_agrees.bind(read, [1]), STARTUP_MS)
	if ok:
		launch.call([returning])
		ok = await wait_until(_roster_agrees.bind(read, [1, 2]), STARTUP_MS)
	if ok:
		var first_id: String = read.call(2)["id"]
		var homes: Dictionary = read.call(0)["homes"]
		var castle: Array = homes.get(first_id, [])
		var other_castle: Array = homes.get(read.call(1)["id"], [])
		ok = (
			castle.size() == 2
			and other_castle.size() == 2
			and (
				Vector2(castle[0], castle[1]).distance_to(Vector2(other_castle[0], other_castle[1]))
				> 48.0
			)
			and await _kill_and_check_homes(read, probes, [1, 2], 1)
		)
		if ok and await _leave(read, probes, 2):
			launch.call([returning, RETURNING_NAME])
			ok = await wait_until(
				func() -> bool:
					var peer: String = read.call(3).get("id", "")
					return (
						peer != first_id
						and _roster_agrees(read, [1, 3])
						and _returning_home_agrees(read, peer, castle)
					),
				STARTUP_MS
			)
			ok = ok and await _kill_and_check_homes(read, probes, [1, 3], 2)
		else:
			ok = false
	for index in probes.size():
		ok = ok and read.call(index).get("errors", []).is_empty()
		if not ok:
			printerr("Dedicated respawn peer %d: %s" % [index, read.call(index)])
	await stop_probes(probes, 5000)
	_remove_dir(dir)
	print(
		"%s dedicated WebSocket home respawns before and after rejoin" % ("PASS" if ok else "FAIL")
	)
	return int(not ok)


func _kill_and_check_homes(
	read: Callable, probes: Array[Dictionary], clients: Array, round: int
) -> bool:
	var homes: Dictionary = read.call(0)["homes"]
	return (
		publish_probe_command(probes[0]["out"] + ".kill", str(round))
		and await wait_until(
			func() -> bool:
				for index in clients:
					var state: Dictionary = read.call(index)
					var peer: String = state["id"]
					var gate: Array = homes.get(peer, [])
					var landing: Variant = state.get("respawned_at")
					var deaths := round if index == 1 else 1
					if (
						gate.size() != 2
						or landing == null
						or state.get("deaths", 0) != deaths
						or state["players"][peer]["respawns"] != deaths
					):
						return false
					var at := Vector2(landing[0], landing[1])
					var own := _position(read, index, peer)
					if (
						at.distance_to(Vector2(gate[0], gate[1])) > 24.0
						or own.distance_to(at) > 3.0
						or not _positions_agree(read, peer, [0] + clients, own)
					):
						return false
				return true,
			SYNC_MS
		)
	)


func _test_dedicated_websocket_pvp() -> int:
	print("-- test_dedicated_websocket_pvp")
	var port := _free_tcp_port()
	if port == 0:
		return 1
	var dir := make_probe_dir("websocket_pvp_%d" % port)
	var args := ["--port=%d" % port, "--websocket", "--pvp"]
	var probes: Array[Dictionary] = [
		spawn_probe(PROBE, dir.path_join("host.json"), args + ["--dedicated"])
	]
	var read := read_probe_at.bind(probes)
	for index in [1, 2]:
		var profile := dir.path_join("p%d" % index)
		probes.append(
			spawn_probe(PROBE, profile + ".json", args + ["--profile=" + profile + ".key"])
		)
		if not await wait_until(_roster_agrees.bind(read, range(1, index + 1)), STARTUP_MS):
			break
	var ok := _roster_agrees(read, [1, 2]) and await _check_websocket_pvp(read, probes)
	ok = ok and await _check_websocket_saturation(read, probes)
	for index in probes.size():
		var state: Dictionary = read.call(index)
		ok = ok and state.get("errors", []).is_empty()
		if not ok:
			printerr("WebSocket PvP peer %d: %s" % [index, state])
	await stop_probes(probes, 5000)
	_remove_dir(dir)
	print("%s dedicated WebSocket PvP" % ("PASS" if ok else "FAIL"))
	return int(not ok)


func _check_websocket_pvp(read: Callable, probes: Array[Dictionary]) -> bool:
	var a: String = read.call(1)["id"]
	var b: String = read.call(2)["id"]
	var origin: Array = read.call(0)["origin"]
	var left := Vector2(origin[0], origin[1])
	var right := left + Vector2(16, 0)
	var a_command: String = probes[1]["out"] + ".pvp"
	var b_command: String = probes[2]["out"] + ".pvp"
	var b_walk: String = probes[2]["out"] + ".walk"
	if (
		not publish_probe_command(a_command, "left")
		or not publish_probe_command(b_command, "right")
		or not await wait_until(
			func() -> bool:
				return (
					_positions_agree(read, a, [0, 1, 2], left)
					and _positions_agree(read, b, [0, 2], right)
				),
			SYNC_MS
		)
	):
		printerr("FAIL WebSocket PvP: starting positions did not reach the server")
		return false
	var moved := (
		publish_probe_command(b_walk, "ui_right")
		and await wait_until(
			func() -> bool:
				var position := _position(read, 0, b)
				return position.is_finite() and position.x > right.x + 48.0,
			SYNC_MS
		)
	)
	DirAccess.remove_absolute(b_walk)
	if (
		not moved
		or not await wait_until(
			func() -> bool:
				var own := _position(read, 2, b)
				return (
					read.call(2).get("motion_stopped", false)
					and _positions_agree(read, b, [0, 1, 2], own)
				),
			SYNC_MS
		)
	):
		printerr("FAIL WebSocket PvP: B's new position did not reach the server and A")
		return false
	if not await _pvp_swing(read, a, a_command, "swing_far") or not _pvp_health(read, b, 6):
		printerr("FAIL WebSocket PvP: sword at the vacated position should miss")
		return false
	if (
		not publish_probe_command(b_command, "return")
		or not await wait_until(_positions_agree.bind(read, b, [0, 1, 2], right), SYNC_MS)
	):
		printerr("FAIL WebSocket PvP: B did not return to sword range on all peers")
		return false
	if (
		not await _pvp_swing(read, b, b_command, "swing_left")
		or not await wait_until(_pvp_health.bind(read, a, 5), SYNC_MS)
	):
		printerr("FAIL WebSocket PvP: B's sword should damage A")
		return false
	var hit := (
		await _pvp_swing(read, a, a_command, "swing_right")
		and await wait_until(_pvp_health.bind(read, b, 5), SYNC_MS)
	)
	if not hit:
		printerr("FAIL WebSocket PvP: A's sword should damage B")
	return hit


func _check_websocket_saturation(read: Callable, probes: Array[Dictionary]) -> bool:
	var observer: String = read.call(1)["id"]
	var mover: String = read.call(2)["id"]
	var before := _position(read, 0, mover)
	var walk: String = probes[2]["out"] + ".walk"
	var ok := (
		publish_probe_command(probes[0]["out"] + ".saturate", observer)
		and publish_probe_command(walk, "ui_right")
		and await wait_until(
			func() -> bool:
				var after := _position(read, 0, mover)
				return _roster_agrees(read, [2]) and after.is_finite() and after.x > before.x + 16,
			SYNC_MS
		)
	)
	DirAccess.remove_absolute(walk)
	if not ok:
		printerr("FAIL WebSocket PvP: saturated peer stayed connected or healthy peer stopped")
	return ok


func _pvp_swing(read: Callable, actor: String, command: String, action: String) -> bool:
	var active := func() -> bool:
		return read.call(0).get("players", {}).get(actor, {}).get("swinging", false)
	return (
		publish_probe_command(command, action)
		and await wait_until(active, SYNC_MS)
		and await wait_until(func() -> bool: return not active.call(), SYNC_MS)
	)


func _pvp_health(read: Callable, target: String, hp: int) -> bool:
	for index in [0, 1, 2]:
		if read.call(index).get("players", {}).get(target, {}).get("hp") != hp:
			return false
	return true


func _test_dedicated_join_password() -> int:
	print("-- test_dedicated_join_password")
	return await _check_password_join(false) + await _check_password_join(true)


func _check_password_join(websocket: bool) -> int:
	var port := _free_tcp_port() if websocket else _free_udp_port()
	if port == 0:
		printerr("FAIL dedicated password: no free port")
		return 1
	var dir := make_probe_dir("join_password_%d_%d" % [OS.get_process_id(), port])
	var args := ["--port=%d" % port, "--dedicated", "--island-homes"]
	if websocket:
		args.append("--websocket")
	var env := "FLAGORIA_SERVER_PASSWORD"
	var previous := OS.get_environment(env)
	var password := "fixture passphrase"
	var server_log := dir.path_join("server.log")
	OS.set_environment(env, password)
	var host := spawn_probe(PROBE, dir.path_join("server.json"), args, false, server_log)
	var probes: Array[Dictionary] = [host]
	OS.set_environment(env, previous)
	var ok := await wait_until(
		func() -> bool: return read_probe_at(0, probes).get("id") == "1", STARTUP_MS
	)
	if ok:
		var scene := mount_main_scene()
		var menu := scene.get_node("CanvasLayer2/MainMenu") as Control
		var field := scene.get_node("%JoinPassword") as LineEdit
		var status := menu.get_node("MultiplayerPanel/VBoxContainer/JoinStatus") as Label
		var endpoint := ("ws://" if websocket else "") + ("127.0.0.1:%d" % port)
		scene.address_entry.text = endpoint
		scene.get_node("%JoinName").text = "Password join fixture"
		for attempt in ["wrong", ""]:
			field.text = attempt
			scene.add_player_joined(port)
			var rejected := await wait_until(
				func() -> bool:
					return (
						status.is_visible_in_tree() and status.text.begins_with("Wrong password.")
					),
				SYNC_MS
			)
			ok = ok and rejected and field.text.is_empty() and scene.address_entry.text == endpoint
		field.text = password
		scene.add_player_joined(port)
		var admitted := await wait_until(
			func() -> bool:
				var peer_id: int = scene.multiplayer.get_unique_id()
				var spawned: Dictionary = read_probe_at(0, probes).get("picked", {})
				return (
					peer_id > 1
					and spawned.has(str(peer_id))
					and scene.has_node("World/%d" % peer_id)
				),
			SYNC_MS
		)
		var state := read_probe_at(0, probes)
		var spawned: Dictionary = state.get("picked", {})
		ok = ok and admitted and spawned.size() == 1 and state.get("errors", []).is_empty()
		var peer := str(scene.multiplayer.get_unique_id())
		scene.session_peer.close()
		scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		scene.queue_free()
		await process_frame
		if ok:
			ok = await wait_until(
				func() -> bool: return not read_probe_at(0, probes).get("players", {}).has(peer),
				SYNC_MS
			)
			ok = ok and _session_log_matches(server_log, [peer], 2, "wrong password")
	await stop_probes(probes, 5000)
	_remove_dir(dir)
	print(
		(
			"%s dedicated password (%s)"
			% ["PASS" if ok else "FAIL", "WebSocket" if websocket else "UDP"]
		)
	)
	return int(not ok)


func _run_session(websocket: bool) -> int:
	var port := _free_tcp_port() if websocket else _free_udp_port()
	if port == 0:
		printerr("FAIL dedicated session: no free port")
		return 1

	var dir := make_probe_dir("session_smoke_%d_%d" % [OS.get_process_id(), port])
	var profile := dir.path_join("actor.key")
	var server_log := dir.path_join("server.log")
	var probes: Array[Dictionary] = []
	var extras := ["--websocket", "--fog-rejoin", "--trader-purchases"] if websocket else []
	var launch := func(args: Array) -> void:
		var out := dir.path_join("p%d.json" % probes.size())
		var log_path := server_log if probes.is_empty() else ""
		probes.append(
			spawn_probe(
				PROBE, out, ["--port=%d" % port, "--island-homes"] + extras + args, false, log_path
			)
		)
	var read := read_probe_at.bind(probes)
	launch.call(["--dedicated", "--seat-hold=7"])
	launch.call(["--profile=" + dir.path_join("observer.key")])
	var ok := await wait_until(
		func() -> bool:
			var observer: String = read.call(1).get("id", "")
			return _roster_agrees(read, [1]) and _owns_home(read, observer, [0, 1]),
		STARTUP_MS
	)
	var traders: Dictionary = read.call(0).get("traders", {})
	if ok:
		launch.call(["--profile=" + profile])
		ok = await wait_until(_roster_agrees.bind(read, [1, 2]), STARTUP_MS)
	if ok:
		ok = await wait_until(_homes_agree.bind(read), SYNC_MS)
		if not ok:
			printerr("FAIL dedicated session: clients did not spawn at their replicated homes")
	if ok:
		ok = await wait_until(_traders_agree.bind(read, traders, [1, 2]), SYNC_MS)
		if not ok:
			printerr("FAIL dedicated session: each home needs its own replicated trader")
	if ok and websocket:
		var castles: Dictionary = read.call(0).get("castle_owners", {})
		if castles.size() != 2:
			printerr("FAIL dedicated session: expected exactly two homes, got ", castles)
			ok = false
	if ok and websocket:
		ok = await _reject_when_homes_reserved(port) and await _buy_at_both_homes(read, probes)
	if ok:
		ok = await _move_and_build(read, probes, websocket)
		if ok:
			ok = await _rejoin(read, launch, probes, profile, websocket)
		if ok and not await wait_until(_traders_agree.bind(read, traders, [1, 3]), SYNC_MS):
			printerr("FAIL dedicated session: rejoin changed the traders")
			ok = false
		if ok:
			ok = await _reclaim(read, launch, probes, profile)
		if ok:
			ok = await _restart(read, launch, probes, dir, profile, websocket)
	else:
		printerr("FAIL dedicated session: opening did not sync")
	for index in probes.size():
		if not read.call(index).get("errors", []).is_empty():
			printerr("FAIL dedicated session: peer %d logged errors" % index)
			ok = false
	if not ok:
		for index in probes.size():
			printerr("dedicated session peer %d: %s" % [index, read.call(index)])
	await stop_probes(probes, 5000)
	_remove_dir(dir)
	if ok:
		print("PASS dedicated session (%s)" % ("WebSocket" if websocket else "UDP"))
	return int(not ok)


func _session_log_matches(
	path: String, accepted: Array[String], rejected_count: int, rejection_reason: String
) -> bool:
	var started := Time.get_ticks_usec()
	var sessions := {}
	var prefix := "Dedicated peer "
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if not line.begins_with(prefix):
			continue
		var fields := line.trim_suffix("\r").trim_prefix(prefix).split(" ", true, 1)
		var peer := fields[0]
		if fields.size() != 2 or peer.to_int() <= 1 or str(peer.to_int()) != peer:
			printerr("FAIL dedicated lifecycle log: invalid peer field")
			return false
		if not sessions.has(peer):
			sessions[peer] = PackedStringArray()
		sessions[peer].append(fields[1])
	if sessions.size() != accepted.size() + rejected_count:
		printerr("FAIL dedicated lifecycle log: unexpected peer set")
		return false

	var joined := RegEx.create_from_string(
		(
			"\\Aconnected\\njoined: slot=[0-9]+ build=dev"
			+ "\\ndisconnected: reason=peer_connection_closed session_ms=[0-9]+\\z"
		)
	)
	var rejected := RegEx.create_from_string(
		(
			"\\Aconnected\\nrejected: %s\\ndisconnected: reason=join_rejected session_ms=[0-9]+\\z"
			% rejection_reason
		)
	)
	var missing := accepted.duplicate()
	for peer: String in sessions:
		var expected := joined if peer in missing else rejected
		if expected.search("\n".join(sessions[peer])) == null:
			printerr("FAIL dedicated lifecycle log: unexpected sequence for peer %s" % peer)
			return false
		missing.erase(peer)
	if not missing.is_empty():
		printerr("FAIL dedicated lifecycle log: missing accepted peer")
		return false
	print("PASS dedicated lifecycle log (%d us)" % (Time.get_ticks_usec() - started))
	return true


func _check_lifecycle_before_restart(
	read: Callable, probes: Array[Dictionary], path: String, websocket: bool
) -> bool:
	var accepted: Array[String] = []
	for index in range(1, probes.size()):
		accepted.append(read.call(index)["id"])
	if (
		not await _leave(read, probes, probes.size() - 1)
		or not publish_probe_command(probes[1]["out"] + ".leave", "")
	):
		printerr("FAIL dedicated lifecycle log: could not close remaining sessions")
		return false
	if not await wait_until(
		func() -> bool:
			var state: Dictionary = read.call(0)
			return state.has("players") and state["players"].is_empty(),
		SYNC_MS
	):
		printerr("FAIL dedicated lifecycle log: peers did not disconnect before restart")
		return false
	return _session_log_matches(path, accepted, int(websocket), "no starting island available")


func _free_tcp_port() -> int:
	var listener := TCPServer.new()
	if listener.listen(0, "127.0.0.1") != OK:
		return 0
	var port := listener.get_local_port()
	listener.stop()
	return port


func _homes_agree(read: Callable) -> bool:
	var homes: Dictionary = read.call(0).get("homes", {})
	if (
		homes.size() != 2
		or read.call(1).get("homes") != homes
		or read.call(2).get("homes") != homes
	):
		return false
	var gates := homes.values()
	if Vector2(gates[0][0], gates[0][1]).distance_to(Vector2(gates[1][0], gates[1][1])) < 704.0:
		return false
	for peer: String in homes:
		if not _owns_home(read, peer, [0, 1, 2]):
			return false
		var gate := Vector2(homes[peer][0], homes[peer][1])
		for viewer in [0, 1, 2]:
			if _position(read, viewer, peer).distance_to(gate) > 24.0:
				return false
	return true


func _buy_at_both_homes(read: Callable, probes: Array[Dictionary]) -> bool:
	for command: String in ["open", "buy"]:
		for index in [1, 2]:
			if not publish_probe_command(probes[index]["out"] + ".trade", command):
				return false
		if not await wait_until(
			func() -> bool:
				for index in [1, 2]:
					var state: Dictionary = read.call(index)
					if not state.get("trade_open", false):
						return false
					if command == "buy" and (state.get("bombs") != 6 or state.get("wood") != 0):
						return false
				return true,
			SYNC_MS
		):
			printerr("FAIL dedicated session: both home traders could not %s" % command)
			return false
	return true


func _traders_agree(read: Callable, traders: Dictionary, viewers: Array) -> bool:
	if traders.size() != 2 or read.call(0).get("traders") != traders:
		return false
	for viewer: int in viewers:
		if read.call(viewer).get("traders") != traders:
			return false
	for gate: Array in read.call(0).get("homes", {}).values():
		var near := false
		for at: Array in traders.values():
			if Vector2(at[0], at[1]).distance_to(Vector2(gate[0], gate[1])) <= 128.0:
				near = true
		if not near:
			return false
	return true


func _owns_home(read: Callable, peer: String, viewers: Array) -> bool:
	var gate: Array = read.call(0).get("homes", {}).get(peer, [])
	if gate.size() != 2:
		return false
	var key := str(Vector2(gate[0], gate[1]))
	for viewer in viewers:
		if read.call(viewer).get("castle_owners", {}).get(key) != peer:
			return false
	return true


func _move_and_build(read: Callable, probes: Array[Dictionary], websocket: bool) -> bool:
	var actor: String = read.call(2)["id"]
	var start := _position(read, 2, actor)
	var command: String = probes[2]["out"] + ".walk"
	var moved := false
	if (
		websocket
		and not await wait_until(
			func() -> bool: return read.call(2).get("chart_ready", false), SYNC_MS
		)
	):
		printerr("FAIL dedicated session: starting ground was not charted")
		return false
	var actions := ["ui_right", "ui_left", "ui_down", "ui_up"]
	if websocket:
		actions = ["ui_down", "ui_right", "ui_left", "ui_up"]
	for action in actions:
		if not publish_probe_command(command, action):
			printerr("FAIL dedicated session: could not send movement input")
			return false
		moved = await wait_until(
			func() -> bool:
				var own := _position(read, 2, actor)
				return (
					own.is_finite()
					and own.distance_to(start) >= MOVE_DISTANCE
					and (not websocket or not read.call(2).get("fog_witness", []).is_empty())
				),
			3000 if websocket else 1500
		)
		DirAccess.remove_absolute(command)
		if moved:
			break
	if (
		not moved
		or not await wait_until(
			func() -> bool:
				var own := _position(read, 2, actor)
				return (
					own.distance_to(start) >= MOVE_DISTANCE
					and read.call(2).get("motion_stopped", false)
					and _positions_agree(read, actor, [0, 1, 2], own)
				),
			SYNC_MS
		)
	):
		printerr("FAIL dedicated session: movement did not reach the server and observer")
		return false

	if websocket:
		var build: String = probes[2]["out"] + ".build"
		if (
			not publish_probe_command(build, "")
			or not await wait_until(
				func() -> bool:
					var wall: Array = read.call(2).get("built_wall", [])
					return (
						wall.size() == 3
						and read.call(0).get("built_wall") == wall
						and read.call(1).get("built_wall") == wall
						and wall[2] == actor
					),
				SYNC_MS
			)
		):
			printerr("FAIL dedicated WebSocket session: wall did not reach the server and observer")
			return false
	return true


func _rejoin(
	read: Callable, launch: Callable, probes: Array[Dictionary], profile: String, websocket: bool
) -> bool:
	var actor: String = read.call(2)["id"]
	var observer: String = read.call(1)["id"]
	var position := _position(read, 0, actor)
	var home: Array = read.call(0)["homes"][actor]
	var witness: Array = read.call(2).get("fog_witness", [])
	if websocket and witness.size() != 2:
		printerr("FAIL dedicated session: no drawn and charted cell beyond the rejoin window")
		return false
	if websocket:
		var silence_path: String = probes[2]["out"] + ".silence"
		if (
			not publish_probe_command(silence_path, "")
			or not await wait_until(
				func() -> bool: return read.call(2).get("silent", false), SYNC_MS
			)
			or not read.call(0).get("players", {}).has(actor)
		):
			printerr("FAIL dedicated session: client silence did not leave its seat occupied")
			return false
	elif not await _leave(read, probes, 2):
		printerr("FAIL dedicated session: original client did not leave")
		return false
	var args := ["--profile=" + profile, RETURNING_NAME]
	if websocket:
		args.append("--fog-witness=%d,%d" % [witness[0], witness[1]])
	launch.call(args)
	if not await wait_until(
		func() -> bool:
			var returning: String = read.call(3).get("id", "")
			return (
				returning != actor
				and _roster_agrees(read, [1, 3])
				and _positions_agree(read, returning, [0, 1, 3], position)
				and _returning_home_agrees(read, returning, home)
				and _owns_home(read, returning, [0, 1, 3])
				and _owns_home(read, observer, [0, 1, 3])
				and (not websocket or _wall_owner_agrees(read, returning))
			),
		STARTUP_MS
	):
		printerr(
			"FAIL dedicated session: rejoin did not restore position and ownership under a new peer"
		)
		return false
	if not websocket:
		return true
	var restored := await wait_until(
		func() -> bool:
			var state: Dictionary = read.call(3)
			return state.get("witness_charted", false) and state.get("witness_drawn", false),
		SYNC_MS
	)
	if not restored:
		if read.call(3).get("witness_charted", false):
			printerr(
				"FAIL dedicated WebSocket session: restored chart cell %s is fogged" % [witness]
			)
		else:
			printerr("FAIL dedicated WebSocket session: chart did not restore %s" % [witness])
	return restored


func _wall_owner_agrees(read: Callable, owner: String) -> bool:
	var wall: Array = read.call(0).get("built_wall", [])
	return (
		wall.size() == 3
		and wall[2] == owner
		and read.call(1).get("built_wall") == wall
		and read.call(3).get("built_wall") == wall
	)


func _leave(read: Callable, probes: Array[Dictionary], index: int) -> bool:
	var peer: String = read.call(index)["id"]
	if not publish_probe_command(probes[index]["out"] + ".leave", ""):
		return false
	var gone := await wait_until(
		func() -> bool:
			return (
				not OS.is_process_running(probes[index]["pid"])
				and not read.call(0).get("players", {}).has(peer)
				and not read.call(1).get("players", {}).has(peer)
			),
		SYNC_MS
	)
	if gone:
		probes[index]["pid"] = -1
	return gone


func _reclaim(read: Callable, launch: Callable, probes: Array[Dictionary], profile: String) -> bool:
	var returning: String = read.call(3)["id"]
	var saved_position := _position(read, 0, returning)
	var home: Array = read.call(0)["homes"][returning]
	var released := func() -> bool:
		return (
			read.call(0).get("unclaimed_homes", 0) == 1
			and read.call(1).get("unclaimed_homes", 0) == 1
		)
	if not await _leave(read, probes, 3) or not await wait_until(released, 14000):
		printerr("FAIL dedicated session: disconnected seat was not released")
		return false
	var guest_profile := profile.get_base_dir().path_join("visitor.key")
	if DirAccess.make_dir_absolute(guest_profile + ".lock") != OK:
		printerr("FAIL dedicated session: could not reserve the guest key path")
		return false
	launch.call(["--profile=" + guest_profile])
	if not await wait_until(
		func() -> bool:
			var visitor: String = read.call(4).get("id", "")
			return (
				_roster_agrees(read, [1, 4])
				and read.call(0).get("homes", {}).get(visitor) == home
				and read.call(4).get("homes", {}).get(visitor) == home
			),
		STARTUP_MS
	):
		printerr("FAIL dedicated session: newcomer did not take the reclaimed seat")
		return false
	if not await _leave(read, probes, 4) or not await wait_until(released, 2000):
		printerr("FAIL dedicated session: guest seat was not released on disconnect")
		return false
	launch.call(["--profile=" + profile, RETURNING_NAME])
	if not await wait_until(
		func() -> bool:
			var owner: String = read.call(5).get("id", "")
			return (
				_roster_agrees(read, [1, 5])
				and _positions_agree(read, owner, [0, 1, 5], saved_position)
			),
		STARTUP_MS
	):
		printerr("FAIL dedicated session: expired reservation lost profile position")
		return false
	return true


func _restart(
	read: Callable,
	launch: Callable,
	probes: Array[Dictionary],
	dir: String,
	profile: String,
	websocket: bool
) -> bool:
	var previous: int = probes.size() - 1
	var returning: String = read.call(previous)["id"]
	var position := _position(read, 0, returning)
	var path := dir.path_join("world.flagoria")
	var checkpoint: String = probes[0]["out"] + ".checkpoint"
	if (
		not publish_probe_command(checkpoint, path)
		or not await wait_until(
			func() -> bool:
				return not FileAccess.file_exists(checkpoint) and FileAccess.file_exists(path),
			SYNC_MS
		)
	):
		printerr("FAIL dedicated identity: world checkpoint was not saved")
		return false
	if not await _check_lifecycle_before_restart(
		read, probes, dir.path_join("server.log"), websocket
	):
		return false
	await stop_probes(probes, 5000)
	for probe in probes:
		probe["pid"] = -1
	DirAccess.remove_absolute(dir.path_join("host_pending"))
	DirAccess.remove_absolute(dir.path_join("host_listening"))
	var host := probes.size()
	var wrong := host + 1
	var owner := host + 2
	launch.call(["--dedicated", "--load-world=" + path])
	launch.call(
		["--profile=" + dir.path_join("other.key"), "--name=RETURNING PLAYER", "--observe-join"]
	)
	if (
		not await wait_until(
			func() -> bool: return not str(read.call(wrong).get("join_result", "")).is_empty(),
			STARTUP_MS
		)
		or (
			read.call(wrong).get("join_result")
			!= "This player name is in use or belongs to another device."
		)
	):
		printerr("FAIL dedicated identity: a different key was not refused after restart")
		return false
	launch.call(["--profile=" + profile, RETURNING_NAME])
	if not await wait_until(
		func() -> bool:
			var id: String = read.call(owner).get("id", "")
			return (
				id.to_int() > 1
				and read.call(host).get("players", {}).size() == 1
				and _positions_agree(read, id, [host, owner], position)
			),
		STARTUP_MS
	):
		printerr("FAIL dedicated identity: the original key did not restore progress after restart")
		return false
	return true


func _reject_when_homes_reserved(port: int) -> bool:
	var scene := mount_main_scene()
	var status := (
		scene.get_node("CanvasLayer2/MainMenu/MultiplayerPanel/VBoxContainer/JoinStatus") as Label
	)
	scene.get_node("%JoinName").text = "First join fixture"
	scene.address_entry.text = "ws://127.0.0.1:%d" % port
	scene.add_player_joined(port)
	var message := "All starting islands are occupied or reserved. Try again later."
	var rejected := await wait_until(
		func() -> bool: return status.is_visible_in_tree() and status.text == message, SYNC_MS
	)
	scene.session_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	scene.queue_free()
	await process_frame
	if not rejected:
		printerr(
			"FAIL dedicated WebSocket session: a third identity needs an explicit full-world reason"
		)
	return rejected


func _returning_home_agrees(read: Callable, peer: String, home: Array) -> bool:
	for index in [0, 1, 3]:
		if read.call(index).get("homes", {}).get(peer) != home:
			return false
	return true


func _roster_agrees(read: Callable, clients: Array) -> bool:
	var ids: Array[String] = []
	for index in clients:
		var id: String = read.call(index).get("id", "")
		if id.to_int() <= 1 or id in ids:
			return false
		ids.append(id)
	for index in [0] + clients:
		var players: Dictionary = read.call(index).get("players", {})
		if players.size() != ids.size() or not players.has_all(ids):
			return false
	return true


func _position(read: Callable, index: int, id: String) -> Vector2:
	var pos: Array = read.call(index).get("players", {}).get(id, {}).get("pos", [])
	return Vector2(pos[0], pos[1]) if pos.size() == 2 else Vector2.INF


func _positions_agree(read: Callable, id: String, viewers: Array, position: Vector2) -> bool:
	if not position.is_finite():
		return false
	for index in viewers:
		if _position(read, index, id).distance_to(position) >= 1.0:
			return false
	return true


func _test_websocket_map_join_budget() -> int:
	print("-- test_websocket_map_join_budget")
	var port := _free_tcp_port()
	if port == 0:
		return 1
	var dir := make_probe_dir("ws_map_join_%d" % port)
	var args := ["--port=%d" % port, "--websocket", "--populated-map"]
	var probes: Array[Dictionary] = [
		spawn_probe(PROBE, dir.path_join("host.json"), args + ["--dedicated"]),
		spawn_probe(
			PROBE,
			dir.path_join("observer.json"),
			args + ["--profile=" + dir.path_join("observer.key")]
		),
		spawn_probe(
			PROBE, dir.path_join("actor.json"), args + ["--profile=" + dir.path_join("actor.key")]
		),
	]
	var read := read_probe_at.bind(probes)
	var ok := await wait_until(_roster_agrees.bind(read, [1, 2]), STARTUP_MS)
	if ok:
		probes.append(
			spawn_probe(
				PROBE,
				dir.path_join("joiner.json"),
				args + ["--slow-reader", "--profile=" + dir.path_join("joiner.key")]
			)
		)
		ok = await wait_until(
			func() -> bool:
				var joiner: Dictionary = read.call(3)
				return joiner.get("map_packets", 0) > 0 and not joiner.get("map_playable", false),
			STARTUP_MS
		)
	if ok:
		var actor: String = read.call(2)["id"]
		var start := _position(read, 1, actor)
		var walk: String = probes[2]["out"] + ".walk"
		var movement_arrived := func() -> bool:
			var position := _position(read, 1, actor)
			return (
				start.is_finite()
				and position.is_finite()
				and position.distance_to(start) >= MOVE_DISTANCE
				and not read.call(3).get("map_playable", false)
			)
		ok = false
		for action in ["ui_down", "ui_right", "ui_left", "ui_up"]:
			if publish_probe_command(walk, action) and await wait_until(movement_arrived, 1500):
				ok = true
				break
		DirAccess.remove_absolute(walk)
		if not ok:
			printerr("FAIL WebSocket map join: observer did not see movement during the pause")
	if probes.size() == 4:
		publish_probe_command(probes[3]["out"] + ".resume", "")
		var complete := await wait_until(
			func() -> bool:
				var host: Dictionary = read.call(0)
				var joiner: Dictionary = read.call(3)
				return (
					joiner.get("map_playable", false)
					and joiner.get("map_digest") == host.get("map_digest")
				),
			SYNC_MS
		)
		var host: Dictionary = read.call(0)
		var joiner: Dictionary = read.call(3)
		var maximum: int = joiner.get("map_packet_max", 0)
		var counts: Array = host.get("map_counts", [0, 0, 0, 0]).map(
			func(count: float) -> int: return int(count)
		)
		print(
			(
				"WebSocket map join: bytes=%s counts=%s max_message=%d peak_outbound=%s"
				% [host.get("map_bytes"), host.get("map_counts"), maximum, host.get("max_buffered")]
			)
		)
		ok = (
			ok
			and complete
			and host.get("map_bytes", 0) > 65536
			and counts.slice(0, 3) == [2200, 80, 40]
			and counts[3] > 0
			and maximum > 0
			and maximum <= 32768
			and host.get("max_buffered", 65535) < 65535
			and host.get("errors", []).is_empty()
			and joiner.get("errors", []).is_empty()
		)
	if not ok:
		for index in probes.size():
			var state: Dictionary = read.call(index)
			print("Map join peer %d: %s" % [index, state])
	await stop_probes(probes, 5000)
	_remove_dir(dir)
	print("%s WebSocket map join budget" % ("PASS" if ok else "FAIL"))
	return int(not ok)
