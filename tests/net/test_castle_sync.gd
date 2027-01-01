extends "res://tests/helpers/test_helpers.gd"
## Starting castles during two-player play (#278). The host places one for
## each peer. Both peers, and a peer that joins later, hold the same castles
## and owners.

const PROBE := "res://tests/castle_sync_probe.gd"
const SEED := 7
const HOME_STARTED := "Siege started at your home castle."
const HOME_ENDED := "Siege ended at your home castle."
const ENEMY_STARTED := "Siege started at home castle (18, 24)."
const ENEMY_ENDED := "Siege ended at home castle (18, 24)."


func _test_castle_owners_two_players() -> int:
	## Seed 7. After the first client joins, both peers hold the host's castle
	## and the client's. A late joiner matches those two and the castle the
	## host places for the late joiner; the first client receives that third
	## castle by broadcast. About 8–15 s alone; stress runs it at the job's tier.
	print("-- test_castle_owners_two_players")
	var session := _open()
	if session.is_empty():
		return 1
	var fail := 0
	var read: Callable = session["read"]
	var launch: Callable = session["launch"]
	var wait_for: Callable = session["wait_for"]
	if not await wait_for.call(func() -> bool: return read.call(0).get("ready", false), 30000):
		printerr("FAIL castle_owners_two_players: the host did not start: %s" % read.call(0))
		fail = 1
	else:
		launch.call(false, "play")
		if not await wait_for.call(func() -> bool: return _pair(read.call(0), read.call(1)), 30000):
			printerr(
				(
					"FAIL castle_owners_two_players: after join host %s client %s"
					% [_brief(read.call(0)), _brief(read.call(1))]
				)
			)
			fail = 1
		else:
			launch.call(false, "watch")
			if not await wait_for.call(func() -> bool: return _trio(read), 30000):
				printerr(
					(
						"FAIL castle_owners_two_players: late joiner host %s client %s joiner %s"
						% [_brief(read.call(0)), _brief(read.call(1)), _brief(read.call(2))]
					)
				)
				fail = 1
		for i in session["outs"].size():
			if not read.call(i).get("errors", []).is_empty():
				printerr(
					(
						"FAIL castle_owners_two_players: peer %d errors %s"
						% [i, read.call(i).get("errors", [])]
					)
				)
				fail = 1
	await _close(session)
	if fail == 0:
		print("PASS test_castle_owners_two_players")
	return fail


func _pair(host: Dictionary, client: Dictionary) -> bool:
	if not host.get("ready", false) or not client.get("ready", false):
		return false
	var builder := int(str(client.get("id", "0")))
	if builder <= 1 or not _same(host, client):
		return false
	var rows: Array = _rows(host)
	if rows.size() != 2:
		return false
	return _owned(rows, 1) and _owned(rows, builder) and _flags(rows) and _blocked(rows)


func _trio(read: Callable) -> bool:
	var host: Dictionary = read.call(0)
	var client: Dictionary = read.call(1)
	var late: Dictionary = read.call(2)
	if not late.get("ready", false) or not _same(host, client) or not _same(host, late):
		return false
	var rows: Array = _rows(host)
	if rows.size() != 3:
		return false
	var builder := int(str(client.get("id", "0")))
	var third := int(str(late.get("id", "0")))
	return (
		builder > 1
		and third > 1
		and third != builder
		and _owned(rows, 1)
		and _owned(rows, builder)
		and _owned(rows, third)
		and _flags(rows)
		and _blocked(rows)
	)


func _same(a: Dictionary, b: Dictionary) -> bool:
	return _key(a) == _key(b) and not _key(a).is_empty()


func _key(data: Dictionary) -> String:
	var parts: PackedStringArray = []
	for row in _rows(data):
		parts.append("%s:%s:%s:%s" % [row["owner"], row["x"], row["y"], row["cells"]])
	parts.sort()
	return "|".join(parts)


func _rows(data: Dictionary) -> Array:
	var out: Array = data.get("castles", [])
	return out if out is Array else []


func _owned(rows: Array, owner: int) -> bool:
	for row in rows:
		if int(row["owner"]) == owner:
			return true
	return false


func _flags(rows: Array) -> bool:
	for row in rows:
		var gate: Array = row.get("gate", [])
		if not row.get("flag_at_gate", false) or gate.size() != 2:
			return false
		if Vector2i(int(gate[0]), int(gate[1])) != TileCatalog.WALL_GATE_H:
			return false
	return true


func _blocked(rows: Array) -> bool:
	for row in rows:
		if int(row.get("blocks", 0)) != 35:
			return false
	return true


func _brief(data: Dictionary) -> String:
	var owners := []
	for row in _rows(data):
		owners.append(int(row["owner"]))
	return (
		"ready=%s owners=%s errors=%s" % [data.get("ready", false), owners, data.get("errors", [])]
	)


func _open() -> Dictionary:
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL castle sync found no free UDP port")
		return {}
	var dir := make_probe_dir("castle_sync_%d_%d" % [OS.get_process_id(), port])
	var params := _spawn_params(SEED, 0.0)
	var saved := MapSave.save_world(
		WorldSave.new(params), "test_castle_%d_%d" % [OS.get_process_id(), port]
	)
	if saved["error"] != "":
		printerr("FAIL castle sync could not save the map: %s" % saved["error"])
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
	launch.call(true, "play")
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
	await stop_probes(session["probes"], 10000)
	_remove_dir(session["dir"])
	DirAccess.remove_absolute(session["saved"])


func _test_castle_siege_two_players() -> int:
	print("-- test_castle_siege_two_players")
	var session := saved_probe_session(
		"castle_siege_two_players", "res://tests/castle_siege_probe.gd", _inland_params(11), []
	)
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	var dir: String = session["dir"]
	var attacker_args := ["--profile=" + dir.path_join("attacker.key"), "--name=Attacker"]
	launch.call(session["host_args"])
	launch.call(attacker_args)
	launch.call(["--watch", "--profile=" + dir.path_join("observer.key"), "--name=Observer"])
	var ok := await _first_siege(session, attacker_args) and await _capture_after_rejoin(session)
	if not ok:
		for i in session["probes"].size():
			printerr("FAIL castle_siege_two_players: peer %d %s" % [i, read.call(i)])
	await close_probe_session(session)
	if ok:
		print("PASS test_castle_siege_two_players")
	return 0 if ok else 1


func _first_siege(session: Dictionary, attacker_args: Array) -> bool:
	var read: Callable = session["read"]
	var probes: Array = session["probes"]
	var host_command: String = probes[0]["out"] + ".siege"
	var client_command: String = probes[1]["out"] + ".siege"
	var peers := [0, 1, 2]
	if not await wait_until(_siege_state.bind(read, 1, 60, false, peers), 20000):
		return false
	var attacker := int(read.call(1).get("peer", 0))
	if (
		attacker <= 1
		or not await wait_until(_siege_scores.bind(read, attacker, 15, 15, 0, peers), 4000)
	):
		return false
	if (
		not publish_probe_command(host_command, "friendly")
		or not await wait_until(
			func() -> bool: return read.call(0).get("friendly_blocked", false), 5000
		)
	):
		return false
	if not _siege_notices(read, peers, [[], [], []]):
		return false
	for hp in [50, 40]:
		if (
			not publish_probe_command(client_command, str(hp))
			or not await wait_until(_siege_state.bind(read, 1, hp, true, peers), 5000)
			or not await wait_until(
				_siege_notices.bind(read, peers, [[HOME_STARTED], [ENEMY_STARTED], []]), 5000
			)
		):
			return false
	return await _rejoin_siege(session, attacker_args, attacker)


func _rejoin_siege(session: Dictionary, attacker_args: Array, previous_attacker: int) -> bool:
	var read: Callable = session["read"]
	var probes: Array = session["probes"]
	var host_command: String = probes[0]["out"] + ".siege"
	var first_client_command: String = probes[1]["out"] + ".siege"
	if (
		not publish_probe_command(first_client_command, "leave")
		or not await wait_until(
			func() -> bool: return not read.call(0).get("peers", {}).has(str(previous_attacker)),
			5000
		)
	):
		return false
	session["launch"].call(attacker_args)
	var peers := [0, 3, 2]
	if not await wait_until(
		func() -> bool:
			return (
				_siege_state(read, 1, 40, true, peers)
				and read.call(3).get("siege_active", false)
				and int(read.call(3).get("peer", 0)) > 1
				and int(read.call(3)["peer"]) != previous_attacker
			),
		12000
	):
		return false
	return (
		publish_probe_command(host_command, "expire")
		and await wait_until(
			_siege_notices.bind(read, peers, [[HOME_STARTED, HOME_ENDED], [ENEMY_ENDED], []]), 5000
		)
	)


func _capture_after_rejoin(session: Dictionary) -> bool:
	var read: Callable = session["read"]
	var probes: Array = session["probes"]
	var host_command: String = probes[0]["out"] + ".siege"
	var client_command: String = probes[3]["out"] + ".siege"
	var attacker := int(read.call(3)["peer"])
	var peers := [0, 3, 2]
	# Capture still follows the real client attack path after the first window expires.
	if (
		not publish_probe_command(client_command, "0")
		or not await wait_until(_siege_state.bind(read, 1, 0, true, peers), 8000)
		or not publish_probe_command(client_command, "capture")
		or not await wait_until(_siege_state.bind(read, attacker, 60, true, peers), 10000)
		or not await wait_until(_siege_scores.bind(read, attacker, 0, 30, 25, peers), 4000)
	):
		return false
	if (
		not publish_probe_command(host_command, "pay")
		or not await wait_until(_siege_scores.bind(read, attacker, 0, 30, 27, peers, 16), 4000)
	):
		return false
	var dir: String = session["dir"]
	session["launch"].call(["--watch", "--profile=" + dir.path_join("late.key"), "--name=Late"])
	peers.append(4)
	return await wait_until(
		func() -> bool:
			return (
				_siege_state(read, attacker, 60, true, peers)
				and _siege_scores(read, attacker, 0, 30, 27, peers, 16)
				and _siege_notices(
					read,
					peers,
					[
						[HOME_STARTED, HOME_ENDED, HOME_STARTED, HOME_ENDED],
						[ENEMY_ENDED, ENEMY_STARTED, ENEMY_ENDED],
						[],
						[],
					]
				)
			),
		12000
	)


func _siege_notices(read: Callable, peers: Array, expected: Array) -> bool:
	for i in peers.size():
		if read.call(peers[i]).get("siege_notices") != expected[i]:
			return false
	return true


func _siege_state(read: Callable, owner: int, hp: int, owner_alert: bool, peers: Array) -> bool:
	for i in peers:
		var snapshot: Dictionary = read.call(i)
		if not snapshot.get("ready", false) or not snapshot.get("errors", []).is_empty():
			return false
		if snapshot.get("owner") != owner or snapshot.get("hp") != hp:
			return false
		var gate: Array = snapshot.get("gate", [])
		if (
			gate.size() != 2
			or Vector2i(int(gate[0]), int(gate[1])) != TileCatalog.CASTLE_KEEP_SOLID
		):
			return false
		if snapshot.get("alert") != (owner_alert and i == 0):
			return false
	return true


func _siege_scores(
	read: Callable,
	attacker: int,
	host_land: int,
	attacker_land: int,
	attacker_earned: int,
	peers: Array,
	observer_total := 15,
) -> bool:
	var totals := {1: host_land, attacker: attacker_land + attacker_earned}
	var land := {1: host_land, attacker: attacker_land}
	for i in peers:
		var peer := int(read.call(i).get("peer", 0))
		if peer <= 0:
			return false
		if peer != 1 and peer != attacker:
			totals[peer] = observer_total if i == 2 else 15
			land[peer] = 15
	for i in peers:
		var state: Dictionary = read.call(i)
		var board: Array = state.get("board", [])
		if board.size() != peers.size():
			return false
		var board_totals := {}
		for row: Array in board:
			board_totals[int(row[0])] = int(row[1])
		if board_totals != totals:
			return false
		if attacker_earned > 0 and state.get("conquest_sites") != ["18,24"]:
			return false
		for peer: int in land:
			if int(state.get("land", {}).get(str(peer), 0)) != land[peer]:
				return false
	return true
