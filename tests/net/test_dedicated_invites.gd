extends "res://tests/helpers/test_helpers.gd"

const PROBE := "res://tests/late_join_probe.gd"
const READY_MS := 35000
const SYNC_MS := 8000
const ADMIN_NAME := "Lookout"
const PLAYER_NAME := "Scout"


func _test_dedicated_invite_flow() -> int:
	print("-- test_dedicated_invite_flow")
	return int(not await _round(false)) + int(not await _round(true))


func _round(websocket: bool) -> bool:
	var port := _port(websocket)
	if port == 0:
		printerr("FAIL invites: no free port")
		return false
	var dir := make_probe_dir("invite_flow_%d_%d" % [OS.get_process_id(), port])
	var peers: Array[Dictionary] = []
	var launch := func(args: Array) -> Dictionary:
		var transport := ["--websocket"] if websocket else []
		var out := dir.path_join("p%d.json" % peers.size())
		var probe := spawn_probe(
			PROBE, out, ["--port=%d" % port, "--invite-fixture"] + transport + args
		)
		peers.append(probe)
		return probe
	var host: Dictionary = launch.call(["--dedicated"])
	var admin: Dictionary = launch.call(
		["--profile=" + dir.path_join("admin.key"), "--name=" + ADMIN_NAME]
	)
	var ok := await wait_until(func() -> bool: return _read(admin).get("admin", false), READY_MS)
	if ok:
		ok = await _exercise(launch, host, admin, dir)
	for peer in peers:
		if not _read(peer).get("errors", []).is_empty():
			ok = false
	if not ok:
		for peer in peers:
			printerr("invite peer: %s" % _read(peer))
	await stop_probes(peers, 5000)
	_remove_dir(dir)
	print(
		(
			"%s dedicated invites (%s)"
			% ["PASS" if ok else "FAIL", "WebSocket" if websocket else "UDP"]
		)
	)
	return ok


func _exercise(launch: Callable, host: Dictionary, admin: Dictionary, dir: String) -> bool:
	var named := ["--name=" + PLAYER_NAME]
	var original_args := named + ["--profile=" + dir.path_join("original.key")]
	if not await _refused(launch.call(original_args)):
		printerr("FAIL invites: new username entered without an invite")
		return false
	var code := await _issue(admin, "")
	if code.is_empty():
		printerr("FAIL invites: the first verified player could not issue an invite")
		return false
	var original: Dictionary = launch.call(original_args + ["--invite=" + code])
	if not await _admitted(host, original):
		printerr("FAIL invites: valid invite was not redeemed")
		return false
	var saved_position := await _move(host, original)
	if not saved_position.is_finite() or not await _leave(host, original):
		printerr("FAIL invites: original player did not move and leave")
		return false
	var replacement_args := named + ["--profile=" + dir.path_join("replacement.key")]
	if not await _refused(launch.call(replacement_args + ["--invite=" + code])):
		printerr("FAIL invites: an invite was redeemed twice")
		return false
	return await _verify_reissue(
		launch, host, admin, original_args, replacement_args, code, saved_position
	)


func _verify_reissue(
	launch: Callable,
	host: Dictionary,
	admin: Dictionary,
	original_args: Array,
	replacement_args: Array,
	code: String,
	saved_position: Vector2
) -> bool:
	var next_code := await _issue(admin, code)
	if next_code.is_empty():
		printerr("FAIL invites: admin could not reissue the invite")
		return false
	var retry: Dictionary = launch.call(original_args + ["--invite=" + code])
	if await _refused(retry) or not await _admitted(host, retry) or not await _leave(host, retry):
		printerr("FAIL invites: the bound device could not retry with its redeemed code")
		return false
	var moved: Dictionary = launch.call(replacement_args + ["--invite=" + next_code])
	if not await _admitted(host, moved) or _position(host, moved).distance_to(saved_position) > 1.0:
		printerr("FAIL invites: the new device did not inherit the original position")
		return false
	if not await _leave(host, moved) or not await _refused(launch.call(original_args)):
		printerr("FAIL invites: the previous device could still use the username")
		return false
	if not await _admitted(host, launch.call(replacement_args)):
		printerr("FAIL invites: the replacement device still needed an invite")
		return false
	return true


func _port(websocket: bool) -> int:
	if not websocket:
		return _free_udp_port()
	var listener := TCPServer.new()
	if listener.listen(0, "127.0.0.1") != OK:
		return 0
	var port := listener.get_local_port()
	listener.stop()
	return port


func _read(probe: Dictionary) -> Dictionary:
	return read_probe_result(probe["out"])


func _refused(probe: Dictionary) -> bool:
	return (
		await wait_until(
			func() -> bool: return _read(probe).get("join_result") in ["refused", "connected"],
			READY_MS
		)
		and _read(probe).get("join_result") == "refused"
	)


func _admitted(host: Dictionary, client: Dictionary) -> bool:
	return await wait_until(func() -> bool: return _position(host, client).is_finite(), READY_MS)


func _issue(admin: Dictionary, previous: String) -> String:
	if not publish_probe_command(admin["out"] + ".invite", PLAYER_NAME):
		return ""
	if await wait_until(
		func() -> bool: return _read(admin).get("issued_invite", "") not in ["", previous], SYNC_MS
	):
		return _read(admin)["issued_invite"]
	return ""


func _position(host: Dictionary, client: Dictionary) -> Vector2:
	var id: String = _read(client).get("id", "")
	var pos: Array = _read(host).get("players", {}).get(id, {}).get("pos", [])
	return Vector2(pos[0], pos[1]) if pos.size() == 2 else Vector2.INF


func _move(host: Dictionary, client: Dictionary) -> Vector2:
	var start := _position(host, client)
	var command: String = client["out"] + ".walk"
	for action in ["ui_right", "ui_left", "ui_down", "ui_up"]:
		if not publish_probe_command(command, action):
			return Vector2.INF
		var moved := await wait_until(
			func() -> bool:
				var at := _position(host, client)
				return at.is_finite() and at.distance_to(start) >= 4.0,
			1500
		)
		DirAccess.remove_absolute(command)
		if (
			moved
			and await wait_until(
				func() -> bool: return _read(client).get("motion_stopped", false), SYNC_MS
			)
		):
			return _position(host, client)
	return Vector2.INF


func _leave(host: Dictionary, client: Dictionary) -> bool:
	if not publish_probe_command(client["out"] + ".leave", ""):
		return false
	return await wait_until(
		func() -> bool:
			return (
				not OS.is_process_running(client["pid"]) and not _position(host, client).is_finite()
			),
		SYNC_MS
	)
