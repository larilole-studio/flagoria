extends "res://tests/helpers/test_helpers.gd"
## The client and host converge before each next action. A third peer replays the result.

const Fixture := preload("res://tests/helpers/construction_fixture.gd")
const PROBE := "res://tests/construction_passage_probe.gd"


func _test_construction_passage_two_players() -> int:
	print("-- test_construction_passage_two_players")
	var params := MapGenParams.make_world_defaults()
	# The fixture pins a channel and walls on the Medium seed-11 world.
	params.set_island_size(MapGenParams.MEDIUM)
	params.altitude_seed = 11
	params.moisture_seed = 12
	params.temperature_seed = 13
	params.items_seed = 14
	params.biome_seed = 15
	var session := saved_probe_session("construction_passage", PROBE, params, [])
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	launch.call(session["host_args"])
	launch.call([])
	var ok := await wait_until(
		func() -> bool:
			return read.call(0).get("phase") == "ready" and read.call(1).get("phase") == "ready",
		12000
	)
	if ok:
		ok = await _play_construction(session, read)
	else:
		printerr("FAIL construction passage: peers not ready: ", read.call(0), read.call(1))
	await close_probe_session(session)
	if ok:
		print("PASS test_construction_passage_two_players")
	return int(not ok)


func _play_construction(session: Dictionary, read: Callable) -> bool:
	var client: String = read.call(1)["id"]
	for row: Array in [
		[1, "start bridge", _bridge_matches.bind(Fixture.JOIN_PENDING)],
		[1, "join bridge", _bridge_matches.bind(Fixture.STRAIGHT)],
		[1, "add junction", _bridge_matches.bind(Fixture.JUNCTION)],
		[1, "remove branch", _bridge_matches.bind(Fixture.STRAIGHT)],
		[1, "client crosses", _at_cell.bind(client, Fixture.FAR_SHORE)],
		[1, "place tower", func(peer: Dictionary) -> bool: return peer.get("tower", false)],
		[0, "host crosses", _at_cell.bind("1", Fixture.FAR_SHORE)],
		[1, "place wall", _wall_matches.bind(client, false, 14)],
		[1, "toggle gate", _wall_matches.bind(client, true, 14)],
		[1, "cross gate", _at_cell.bind(client, Fixture.NORTH)],
		[0, "damage wall", _wall_matches.bind(client, true, 11)],
		[0, "break wall", _wall_matches.bind(client, true, -1)],
	]:
		if not await _construction_step(session["probes"], read, row[0], row[1], row[2]):
			return false
	var launch: Callable = session["launch"]
	launch.call([])
	var replayed := await wait_until(
		func() -> bool:
			var late: Dictionary = read.call(2)
			return (
				late.get("phase") == "ready"
				and _same_construction(read.call(0), late)
				and _wall_matches(late, client, true, -1)
				and _bridge_matches(late, Fixture.STRAIGHT)
			),
		12000
	)
	if not replayed:
		printerr(
			(
				"FAIL construction passage: late replay host %s new peer %s"
				% [read.call(0), read.call(2)]
			)
		)
	return replayed


func _construction_step(
	probes: Array[Dictionary], read: Callable, actor: int, action: String, check: Callable
) -> bool:
	if not publish_probe_command(probes[actor]["out"] + ".act", action):
		printerr("FAIL construction passage: cannot send ", action)
		return false
	var finished := await wait_until(
		func() -> bool:
			var host: Dictionary = read.call(0)
			var client: Dictionary = read.call(1)
			if read.call(actor).get("phase") != action:
				return false
			return (
				_has_probe_error(host)
				or _has_probe_error(client)
				or (check.call(host) and check.call(client) and _same_construction(host, client))
			),
		10000
	)
	if finished and not _has_probe_error(read.call(0)) and not _has_probe_error(read.call(1)):
		print("  construction passage: ", action)
		return true
	printerr(
		(
			"FAIL construction passage after %s: host %s client %s"
			% [action, read.call(0), read.call(1)]
		)
	)
	return false


func _same_construction(a: Dictionary, b: Dictionary) -> bool:
	return (
		not _has_probe_error(b)
		and a.get("bridge") == b.get("bridge")
		and a.get("walls") == b.get("walls")
		and a.get("tower") == b.get("tower")
	)


func _has_probe_error(peer: Dictionary) -> bool:
	return not peer.get("error", "").is_empty() or not peer.get("errors", []).is_empty()


func _bridge_matches(peer: Dictionary, expected: Array) -> bool:
	return peer.get("bridge") == expected


func _at_cell(peer: Dictionary, actor: String, cell: Vector2i) -> bool:
	return peer.get("cells", {}).get(actor) == WorldSave.cell_key(cell)


func _wall_matches(peer: Dictionary, owner: String, gated: bool, hp: int) -> bool:
	var walls: Array = peer.get("walls", [])
	if walls.size() != 3:
		return false
	return (
		_wall_state_is(walls[0], int(owner), false, 14)
		and _wall_state_is(walls[1], int(owner), gated, 14)
		and _wall_state_is(walls[2], int(owner) if hp > 0 else 0, false, hp)
	)


func _wall_state_is(wall: Array, owner: int, gated: bool, hp: int) -> bool:
	return int(wall[0]) == owner and wall[1] == gated and int(wall[2]) == hp
