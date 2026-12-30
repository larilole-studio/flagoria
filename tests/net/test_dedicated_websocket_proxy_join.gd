extends "res://tests/helpers/test_helpers.gd"

const PROBE := "res://tests/websocket_proxy_probe.gd"
const STARTUP_MS := 35000
const JOIN_MS := 15000
const SYNC_MS := 8000
const WALL_COUNT := 4


func _test_dedicated_websocket_proxy_join() -> int:
	print("-- test_dedicated_websocket_proxy_join")
	var listener := TCPServer.new()
	if listener.listen(0, "127.0.0.1") != OK:
		printerr("FAIL proxied WebSocket: no free upstream port")
		return 1
	var port := listener.get_local_port()
	listener.stop()
	var dir := make_probe_dir("websocket_proxy_%d" % OS.get_process_id())
	var probes: Array[Dictionary] = []
	_launch(["--dedicated"], probes, dir, port)
	var read := read_probe_at.bind(probes)
	var ok := await wait_until(func() -> bool: return read.call(0).get("id") == "1", STARTUP_MS)
	var proxy_pid := -1
	if ok:
		var script := ProjectSettings.globalize_path("res://tests/helpers/websocket_proxy.py")
		var ready := dir.path_join("proxy-port")
		proxy_pid = OS.create_process("python3", [script, str(port), ready])
		if (
			proxy_pid > 0
			and await wait_until(func() -> bool: return FileAccess.file_exists(ready), 5000)
		):
			var proxy_port := FileAccess.get_file_as_string(ready).to_int()
			if proxy_port > 0:
				ok = await _exercise_joins(dir, read, probes, _launch.bind(probes, dir, proxy_port))
			else:
				printerr("FAIL proxied WebSocket: invalid proxy port")
				ok = false
		else:
			printerr("FAIL proxied WebSocket: proxy did not start")
			ok = false
	else:
		printerr("FAIL proxied WebSocket: dedicated server did not start")
	for index in probes.size():
		if not read.call(index).get("errors", []).is_empty():
			printerr("FAIL proxied WebSocket: peer %d logged errors" % index)
			ok = false
	if not ok:
		for index in probes.size():
			printerr("Proxied WebSocket peer %d: %s" % [index, read.call(index)])
	await stop_probes(probes, 5000)
	if proxy_pid > 0 and OS.is_process_running(proxy_pid):
		OS.kill(proxy_pid)
	return int(not ok)


func _launch(args: Array, probes: Array[Dictionary], dir: String, port: int) -> void:
	var out := dir.path_join("p%d.json" % probes.size())
	var endpoint := ["--port=%d" % port]
	probes.append(spawn_probe(PROBE, out, endpoint + args))


func _exercise_joins(
	dir: String, read: Callable, probes: Array[Dictionary], launch: Callable
) -> bool:
	var builder := ["--profile=" + dir.path_join("builder.key"), "--name=Proxy Builder"]
	launch.call(builder)
	if not await wait_until(_entered.bind(read, 1), JOIN_MS):
		printerr("FAIL proxied WebSocket: seed player did not enter the match")
		return false
	var id: String = read.call(1)["id"]
	if not await _grow_world(read, probes[1]["out"], id):
		printerr("FAIL proxied WebSocket: gameplay changes did not replicate")
		return false
	var walls: Array = read.call(0)["built_walls"]
	print("Proxied WebSocket: %d walls replicated before late join" % walls.size())

	launch.call(["--profile=" + dir.path_join("newcomer.key"), "--name=Proxy Newcomer"])
	if not await wait_until(
		func() -> bool: return _entered(read, 2) and read.call(2).get("built_walls") == walls,
		JOIN_MS
	):
		printerr("FAIL proxied WebSocket: fresh profile did not enter with the grown world")
		return false
	print("PASS proxied WebSocket: fresh profile entered the match")

	var home: Array = read.call(0).get("homes", {}).get(id, [])
	var position := _position(read, 0, id)
	if home.is_empty() or not position.is_finite():
		printerr("FAIL proxied WebSocket: missing builder home or position")
		return false
	if (
		not publish_probe_command(probes[1]["out"] + ".leave", "")
		or not await wait_until(
			func() -> bool:
				return (
					not OS.is_process_running(probes[1]["pid"])
					and not read.call(0).get("players", {}).has(id)
					and not read.call(2).get("players", {}).has(id)
				),
			SYNC_MS
		)
	):
		printerr("FAIL proxied WebSocket: builder did not leave")
		return false
	probes[1]["pid"] = -1
	launch.call(builder)
	var returned := await wait_until(
		func() -> bool:
			var state: Dictionary = read.call(3)
			var returning: String = state.get("id", "")
			return (
				_entered(read, 3)
				and returning != id
				and state.get("built_walls") == walls
				and state.get("homes", {}).get(returning) == home
				and _position(read, 3, returning).distance_to(position) < 1.0
			),
		JOIN_MS
	)
	if returned:
		print("PASS proxied WebSocket: returning profile entered the match")
	else:
		printerr("FAIL proxied WebSocket: returning profile did not enter with its saved state")
	return returned


func _entered(read: Callable, index: int) -> bool:
	var client: Dictionary = read.call(index)
	return client.get("in_game", false) and read.call(0).get("players", {}).has(client.get("id"))


func _grow_world(read: Callable, out: String, id: String) -> bool:
	var start := _position(read, 1, id)
	var walk := out + ".walk"
	if not publish_probe_command(walk, "ui_right"):
		return false
	var moved := await wait_until(
		func() -> bool:
			var position := _position(read, 1, id)
			return position.is_finite() and position.distance_to(start) >= 4.0,
		SYNC_MS
	)
	DirAccess.remove_absolute(walk)
	if (
		not moved
		or not await wait_until(
			func() -> bool:
				return (
					read.call(1).get("motion_stopped", false)
					and _position(read, 0, id).distance_to(_position(read, 1, id)) < 1.0
				),
			SYNC_MS
		)
	):
		return false
	if not publish_probe_command(out + ".build", str(WALL_COUNT)):
		return false
	return await wait_until(
		func() -> bool:
			var walls: Array = read.call(0).get("built_walls", [])
			return walls.size() == WALL_COUNT and read.call(1).get("built_walls") == walls,
		SYNC_MS
	)


func _position(read: Callable, index: int, id: String) -> Vector2:
	var pos: Array = read.call(index).get("players", {}).get(id, [])
	return Vector2(pos[0], pos[1]) if pos.size() == 2 else Vector2.INF
