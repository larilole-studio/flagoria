extends "res://tests/helpers/test_helpers.gd"

const PROBE := preload("res://tests/building_health_probe.gd")


func _mark(cell: Vector2i) -> Array:
	return [cell.x * 16.0 + 8.0, cell.y * 16.0 + 8.0]


func _test_building_health_two_players() -> int:
	print("-- test_building_health_two_players")
	var session := saved_probe_session(
		"building_health_two_players",
		"res://tests/building_health_probe.gd",
		_spawn_params(11, 0.0),
		[]
	)
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	launch.call(session["host_args"])
	launch.call([])
	var read: Callable = session["read"]
	var ready := await wait_until(
		func() -> bool:
			var client: Dictionary = read.call(1)
			var marks := {
				"1": _mark(PROBE.HOST_CELL), client.get("id", ""): _mark(PROBE.CLIENT_CELL)
			}
			return (
				_same_health(read, 2, 3)
				and read.call(0).get("peers") == marks
				and client.get("peers") == marks
			),
		25000
	)
	var ok := false
	if ready:
		ok = await _damage_and_join(session, read, launch)
	for i in session["probes"].size():
		ok = read.call(i).get("errors", []) == [] and ok
	if not ok:
		for i in session["probes"].size():
			printerr("FAIL building_health_two_players: peer %d %s" % [i, read.call(i)])
	await close_probe_session(session)
	if ok:
		print("PASS test_building_health_two_players")
	return 0 if ok else 1


func _damage_and_join(session: Dictionary, read: Callable, launch: Callable) -> bool:
	var client_command: String = session["probes"][1]["out"] + ".attack"
	if not await _reject_void_requests(client_command, read):
		return false
	# The client's sword request must reduce HP on both peers before the late join.
	if (
		not publish_probe_command(client_command, "sword")
		or not await wait_until(_same_health.bind(read, 2, 2), 5000)
		or not read.call(1).get("client_write_refused", false)
	):
		return false
	launch.call(["--watch"])
	if not await wait_until(_same_health.bind(read, 3, 2), 25000):
		return false
	# All three peers must clear every footprint cell after the client's blast.
	if not publish_probe_command(client_command, "bomb"):
		return false
	return await wait_until(_same_health.bind(read, 3, -1), 6000)


func _reject_void_requests(client_command: String, read: Callable) -> bool:
	if (
		not publish_probe_command(client_command, "shore")
		or not await wait_until(
			func() -> bool: return read.call(0).get("client_at_shore", false), 5000
		)
	):
		return false
	if (
		not publish_probe_command(client_command, "void")
		or not await wait_until(
			func() -> bool:
				var host: Dictionary = read.call(0)
				return (
					host.get("void_empty", false)
					and host.get("void_position_refused", false)
					and read.call(1).get("order_refused", false)
				),
			5000
		)
	):
		return false
	if (
		not publish_probe_command(client_command, "stand")
		or not await wait_until(
			func() -> bool:
				var client: Dictionary = read.call(1)
				return (
					read.call(0).get("peers", {}).get(client.get("id", ""))
					== _mark(PROBE.CLIENT_CELL)
				),
			5000
		)
	):
		return false
	return true


func _same_health(read: Callable, count: int, hp: int) -> bool:
	for index in count:
		var peer: Dictionary = read.call(index)
		if not peer.get("ready", false) or peer.get("hp") != hp:
			return false
		if hp == -1 and not peer.get("footprint_clear", false):
			return false
	return true


func _test_tower_raid_damage_two_players() -> int:
	print("-- test_tower_raid_damage_two_players")
	var session := saved_probe_session(
		"tower_raid_damage_two_players",
		"res://tests/building_health_probe.gd",
		_spawn_params(11, 0.0),
		["--raid"],
		OS.has_environment("FLAGORIA_TOWER_RAID_SHOTS")
	)
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	launch.call(session["host_args"])
	launch.call(["--raid"])
	var ok := await wait_until(_raid_peers_ready.bind(read), 25000)
	if ok:
		var path: String = session["probes"][0]["out"] + ".attack"
		ok = (
			publish_probe_command(path, "raid")
			and await wait_until(_raid_tower_cracked.bind(read), 8000)
		)
	if ok:
		ok = await wait_until(_same_health.bind(read, 2, -1), 15000)
	if ok:
		launch.call(["--raid", "--watch"])
		ok = await wait_until(_same_health.bind(read, 3, -1), 25000)
	for i in session["probes"].size():
		ok = read.call(i).get("errors", []) == [] and ok
	if not ok:
		for i in session["probes"].size():
			printerr("FAIL tower_raid_damage_two_players: peer %d %s" % [i, read.call(i)])
	await close_probe_session(session)
	return 0 if ok else 1


func _raid_peers_ready(read: Callable) -> bool:
	var client: Dictionary = read.call(1)
	var marks := {"1": _mark(PROBE.HOST_CELL), client.get("id", ""): _mark(PROBE.RAID_CLIENT_CELL)}
	return (
		_same_health(read, 2, 3)
		and read.call(0).get("peers") == marks
		and client.get("peers") == marks
	)


func _raid_tower_cracked(read: Callable) -> bool:
	for i in 2:
		var peer: Dictionary = read.call(i)
		var hp: int = peer.get("raider_hp", -1)
		if not peer.get("raid_cracked", false) or hp <= 0 or hp > 6:
			return false
	return true


func _test_building_alert_owner_only() -> int:
	print("-- test_building_alert_owner_only")
	var session := saved_probe_session(
		"building_alert_owner_only",
		"res://tests/building_alert_probe.gd",
		_spawn_params(11, 0.0),
		[]
	)
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	launch.call(session["host_args"])
	launch.call([])
	var ok := await wait_until(_alert_state.bind(read, -1, 0), 25000)
	var path: String = session["probes"][0]["out"] + ".hit"
	if ok and publish_probe_command(path, "place"):
		ok = await wait_until(_alert_state.bind(read, 30, 0), 5000)
	else:
		ok = false
	if ok and publish_probe_command(path, "damage"):
		ok = await wait_until(_alert_state.bind(read, 27, 1), 5000)
	else:
		ok = false
	if not ok:
		printerr("FAIL building_alert_owner_only: host %s, owner %s" % [read.call(0), read.call(1)])
	await close_probe_session(session)
	if ok:
		print("PASS test_building_alert_owner_only")
	return 0 if ok else 1


func _alert_state(read: Callable, hp: int, owner_alerts: int) -> bool:
	for i in 2:
		var peer: Dictionary = read.call(i)
		if not peer.get("ready", false) or not peer.get("errors", []).is_empty():
			return false
		if peer.get("hp") != hp or peer.get("alerts") != (0 if i == 0 else owner_alerts):
			return false
	return true
