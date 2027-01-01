extends "res://tests/helpers/dedicated_join_helpers.gd"

const PROBE := "res://tests/late_join_probe.gd"
const STARTUP_MS := 35000
const SYNC_MS := 8000
const RETURNING_NAME := "--name=Returning Player"
const HOME_APPEARANCE := {"color": "gold", "emblem": "diamond"}


func _check_home_respawns() -> int:
	var port := _free_tcp_port()
	if port == 0:
		return 1
	var dir := make_probe_dir("home_respawns_%d" % port)
	var args := ["--port=%d" % port, "--websocket", "--report-homes"]
	var probes: Array[Dictionary] = []
	var launch := func(extra: Array) -> void:
		var probe_dir := dir.path_join("p%d" % probes.size())
		probes.append(spawn_isolated_probe(PROBE, probe_dir + ".json", args + extra, probe_dir))
	var observer := "--profile=" + dir.path_join("observer.key")
	var returning := ["--profile=" + dir.path_join("returning.key"), RETURNING_NAME]
	var read := read_probe_at.bind(probes)
	launch.call(["--dedicated", "--players=2", "--fresh-world"])
	launch.call([observer])
	var ok := await wait_until(_roster_agrees.bind(read, [1]), STARTUP_MS)
	if ok:
		launch.call(returning)
		ok = await wait_until(
			func() -> bool: return _roster_agrees(read, [1, 2]) and _homes_agree(read), STARTUP_MS
		)
	var gates := []
	if ok:
		var homes: Dictionary = read.call(0)["homes"]
		gates = [homes[read.call(1)["id"]], homes[read.call(2)["id"]]]
		ok = await _kill_and_check_homes(read, probes, [1, 2], gates, 1)
		if not ok:
			printerr("FAIL dedicated respawn: fresh homes")
	if ok:
		var first_id: String = read.call(2)["id"]
		ok = await _leave(read, probes, 2)
		if ok:
			launch.call(returning)
			ok = await wait_until(
				func() -> bool:
					return (
						read.call(3).get("id", "") != first_id and _home_roster(read, [1, 3], gates)
					),
				STARTUP_MS
			)
			ok = ok and await _kill_and_check_homes(read, probes, [1, 3], gates, 2)
		if not ok:
			printerr("FAIL dedicated respawn: rejoined homes")
	if ok:
		ok = await _restart_home_respawns(read, launch, probes, dir, observer, returning, gates)
	for index in probes.size():
		ok = ok and read.call(index).get("errors", []).is_empty()
		if not ok:
			var state: Dictionary = read.call(index)
			printerr(
				(
					"Dedicated respawn peer %d: id=%s homes=%s owners=%s landing=%s errors=%s"
					% [
						index,
						state.get("id"),
						state.get("homes"),
						state.get("castle_owners"),
						state.get("respawned_at"),
						state.get("errors"),
					]
				)
			)
	await stop_probes(probes, 5000)
	remove_probe_dir(dir)
	if ok:
		print("PASS dedicated WebSocket home respawns across rejoin, restart and capture")
	return int(not ok)


func _home_roster(read: Callable, clients: Array, gates: Array) -> bool:
	if not _roster_agrees(read, clients):
		return false
	for offset in clients.size():
		var peer: String = read.call(clients[offset])["id"]
		if read.call(0).get("homes", {}).get(peer) != gates[offset]:
			return false
		if not _owns_home(read, peer, [0] + clients):
			return false
	return true


func _restart_home_respawns(
	read: Callable,
	launch: Callable,
	probes: Array[Dictionary],
	dir: String,
	observer: String,
	returning: Array,
	gates: Array
) -> bool:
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
		printerr("FAIL dedicated respawn: checkpoint was not saved")
		return false
	await stop_probes(probes, 5000)
	for probe in probes:
		probe["pid"] = -1
	DirAccess.remove_absolute(dir.path_join("host_pending"))
	DirAccess.remove_absolute(dir.path_join("host_listening"))
	var host := probes.size()
	var restarted := func(index: int) -> Dictionary: return read.call(host + index)
	launch.call(["--dedicated", "--load-world=" + path])
	# Reverse the join order to check that the saved profiles keep their original homes.
	launch.call(returning)
	if not await wait_until(_roster_agrees.bind(restarted, [1]), STARTUP_MS):
		printerr("FAIL dedicated respawn: first client did not join the restarted server")
		return false
	launch.call([observer])
	var active := probes.slice(host)
	var clients := [2, 1]
	if (
		not await wait_until(_home_roster.bind(restarted, clients, gates), STARTUP_MS)
		or not await _kill_and_check_homes(restarted, active, clients, gates, 1)
	):
		printerr("FAIL dedicated respawn: restored homes")
		return false
	var a: String = restarted.call(2)["id"]
	var b: String = restarted.call(1)["id"]
	if (
		not await _set_respawn_castle_owners(restarted, active[0], {a: b, b: a})
		or not await _kill_and_check_homes(restarted, active, clients, [gates[1], gates[0]], 2)
	):
		printerr("FAIL dedicated respawn: each player must use their other owned castle")
		return false
	if (
		not await _set_respawn_castle_owners(restarted, active[0], {a: b, b: b})
		or not await _kill_and_check_homes(restarted, active, clients, gates, 3)
	):
		printerr("FAIL dedicated respawn: use the home seat when no castle is owned")
		return false
	return true


func _set_respawn_castle_owners(read: Callable, host: Dictionary, owners: Dictionary) -> bool:
	var expected := {}
	var homes: Dictionary = read.call(0)["homes"]
	for peer: String in owners:
		var gate: Array = homes[peer]
		expected[str(Vector2(gate[0], gate[1]))] = owners[peer]
	return (
		publish_probe_command(host["out"] + ".home-owners", JSON.stringify(owners))
		and await wait_until(
			func() -> bool:
				for viewer in [0, 1, 2]:
					var actual: Dictionary = read.call(viewer).get("castle_owners", {})
					for key: String in expected:
						if actual.get(key) != expected[key]:
							return false
				return true,
			SYNC_MS
		)
	)


func _kill_and_check_homes(
	read: Callable, probes: Array[Dictionary], clients: Array, gates: Array, round: int
) -> bool:
	var next_deaths := {}
	for index: int in clients:
		next_deaths[index] = int(read.call(index).get("deaths", 0)) + 1
	return (
		publish_probe_command(probes[0]["out"] + ".kill", str(round))
		and await wait_until(
			func() -> bool:
				for offset in clients.size():
					var index: int = clients[offset]
					var state: Dictionary = read.call(index)
					var peer: String = state["id"]
					var gate: Array = gates[offset]
					var landing: Variant = state.get("respawned_at")
					if (
						landing == null
						or state.get("deaths", 0) != next_deaths[index]
						or state["players"][peer]["respawns"] != next_deaths[index]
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


func _owns_home(
	read: Callable, peer: String, viewers: Array, home := [], built_wall := false
) -> bool:
	var gate: Array = read.call(viewers[0]).get("homes", {}).get(peer, [])
	if gate.size() != 2 or (not home.is_empty() and gate != home):
		return false
	var key := str(Vector2(gate[0], gate[1]))
	for viewer in viewers:
		var state: Dictionary = read.call(viewer)
		if state.get("castle_owners", {}).get(key) != peer:
			return false
		if not home.is_empty() and state.get("castle_appearance", {}).get(key) != HOME_APPEARANCE:
			return false
		if built_wall and state.get("built_wall", [null, null, null])[2] != peer:
			return false
	return true


func _leave(read: Callable, probes: Array[Dictionary], index: int) -> bool:
	var peer: String = read.call(index)["id"]
	var check_observer: bool = index != 1 and probes[1]["pid"] != -1
	if not publish_probe_command(probes[index]["out"] + ".leave", ""):
		return false
	var gone := await wait_until(
		func() -> bool:
			return (
				not OS.is_process_running(probes[index]["pid"])
				and not read.call(0).get("players", {}).has(peer)
				and (not check_observer or not read.call(1).get("players", {}).has(peer))
			),
		SYNC_MS
	)
	if gone:
		probes[index]["pid"] = -1
	return gone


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
