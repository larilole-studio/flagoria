extends "res://tests/helpers/test_helpers.gd"
## Towers, capture progress and flags-held points during two-player play (#497).

const PROBE := "res://tests/tower_sync_probe.gd"
const SEED := 7


func _test_tower_place_two_players() -> int:
	## Water request leaves wood unchanged; a land tower and the flags-held
	## totals match on both peers and a late joiner. About 5 s alone; stress
	## runs it at the job's tier.
	print("-- test_tower_place_two_players")
	var session := _open("place")
	if session.is_empty():
		return 1
	var fail := 0
	var read: Callable = session["read"]
	var launch: Callable = session["launch"]
	var wait_for: Callable = session["wait_for"]
	if not await wait_for.call(func() -> bool: return read.call(0).get("ready", false), 30000):
		printerr("FAIL tower_place_two_players: the host did not start: %s" % read.call(0))
		fail = 1
	else:
		launch.call(false, "place")
		if not await wait_for.call(func() -> bool: return read.call(1).get("ready", false), 30000):
			printerr("FAIL tower_place_two_players: the client did not join: %s" % read.call(1))
			fail = 1
		elif not await wait_for.call(func() -> bool: return _placed(read), 20000):
			printerr(
				(
					"FAIL tower_place_two_players: after place host %s client %s"
					% [read.call(0), read.call(1)]
				)
			)
			fail = 1
		elif (
			not publish_probe_command(session["outs"][0] + ".demolish", "place host tower")
			or not await _exercise_demolition(session)
		):
			printerr("FAIL tower demolition: host %s client %s" % [read.call(0), read.call(1)])
			fail = 1
		else:
			launch.call(false, "watch")
			if not await wait_for.call(
				func() -> bool:
					return (
						read.call(2).get("ready", false)
						and _same_place(read.call(2), read.call(0))
						and _same_points(read.call(2), read.call(0))
						and _cleared(read.call(2), ["tower", "barracks", "wall"])
					),
				30000
			):
				printerr(
					(
						"FAIL tower_place_two_players: the late joiner %s host %s"
						% [read.call(2), read.call(0)]
					)
				)
				fail = 1
		for i in session["outs"].size():
			if (
				not read.call(i).get("errors", []).is_empty()
				or str(read.call(i).get("place_error", "")) != ""
			):
				printerr(
					(
						"FAIL tower_place_two_players: peer %d errors %s place %s"
						% [i, read.call(i).get("errors", []), read.call(i).get("place_error", "")]
					)
				)
				fail = 1
	await _close(session)
	if fail == 0:
		print("PASS test_tower_place_two_players")
	return fail


func _exercise_demolition(session: Dictionary) -> bool:
	var read: Callable = session["read"]
	var wait_for: Callable = session["wait_for"]
	var watch: String = session["watch"]
	var peer := str(_peer_id(read.call(1)))
	if not await wait_for.call(_position_synced.bind(read, peer, "far"), 3500):
		return false
	if (
		not publish_probe_command(watch + ".step", "build")
		or not await wait_for.call(_barracks_built.bind(read, int(peer)), 3500)
		or not publish_probe_command(watch + ".step", "wall")
		or not await wait_for.call(_wall_built.bind(read), 3500)
	):
		return false
	var data: Dictionary = read.call(1)["demolition"]
	var targets := {
		"tower": data["footprints"][peer + "tower_wood"],
		"barracks": data["footprints"][peer + "barracks"],
		"wall": [data["wall"]],
	}
	if not publish_probe_command(watch, JSON.stringify(targets)):
		return false
	if not await wait_for.call(
		func() -> bool:
			for index in [0, 1]:
				var checks: Dictionary = read.call(index).get("demolition", {}).get("checks", {})
				for label in targets:
					var cell_counts: Array = checks.get(label, [0, 0])
					if cell_counts[0] != targets[label].size() or cell_counts[1] <= 0:
						return false
			return true,
		3500
	):
		return false
	return (
		await _remove_wall_and_barracks(read, wait_for, watch)
		and publish_probe_command(watch + ".step", "return")
		and await wait_for.call(_position_synced.bind(read, peer, "near"), 3500)
		and publish_probe_command(watch + ".step", "remove tower")
		and await wait_for.call(func() -> bool: return _demolished(read), 3500)
	)


func _barracks_built(read: Callable, peer: int) -> bool:
	var host: Dictionary = read.call(0)
	var client: Dictionary = read.call(1)
	return (
		_tower_count(host) == 2
		and _owner_named(host, "barracks") == peer
		and _same_place(host, client)
		and _balance_is(client, 3, 0)
		and _balance_is(host, 0, 0)
	)


func _wall_built(read: Callable) -> bool:
	var client: Dictionary = read.call(1)
	var wall: Array = client.get("demolition", {}).get("wall", [])
	return (
		_balance_is(client, 0, 0)
		and wall in client.get("demolition", {}).get("walls", [])
		and wall in read.call(0).get("demolition", {}).get("walls", [])
	)


func _remove_wall_and_barracks(read: Callable, wait_for: Callable, watch: String) -> bool:
	for removal in [["wall", 1, 0], ["barracks", 22, 12]]:
		if not publish_probe_command(watch + ".step", "remove " + removal[0]):
			return false
		if not await wait_for.call(
			func() -> bool:
				return (
					_cleared(read.call(0), [removal[0]])
					and _cleared(read.call(1), [removal[0]])
					and _balance_is(read.call(1), removal[1], removal[2])
					and _balance_is(read.call(0), 0, 0)
				),
			3500
		):
			return false
	return true


func _position_synced(read: Callable, peer: String, stage: String) -> bool:
	var client: Dictionary = read.call(1).get("demolition", {})
	var host: Dictionary = read.call(0).get("demolition", {})
	if client.get("stage") != stage:
		return false
	var local: Array = client.get("positions", {}).get(peer, [])
	var remote: Array = host.get("positions", {}).get(peer, [])
	return (
		local.size() == 2
		and remote.size() == 2
		and Vector2(local[0], local[1]).distance_to(Vector2(remote[0], remote[1])) < 4.0
	)


func _cleared(data: Dictionary, targets: Array) -> bool:
	var checks: Dictionary = data.get("demolition", {}).get("checks", {})
	for label in targets:
		var counts: Array = checks.get(label, [])
		if counts.size() != 2 or counts[0] != 0 or counts[1] != 0:
			return false
	return true


func _balance_is(data: Dictionary, wood: int, stone: int) -> bool:
	return int(data.get("wood", -1)) == wood and int(data.get("stone", -1)) == stone


func _demolished(read: Callable) -> bool:
	var host: Dictionary = read.call(0)
	var client: Dictionary = read.call(1)
	return (
		_balance_is(client, 34, 12)
		and _balance_is(host, 0, 0)
		and _cleared(host, ["tower", "barracks", "wall"])
		and _cleared(client, ["tower", "barracks", "wall"])
		and _tower_count(host) == 1
		and _owner_named(host, "tower_wood") == 1
		and _same_place(client, host)
	)


func _placed(read: Callable) -> bool:
	var host: Dictionary = read.call(0)
	var client: Dictionary = read.call(1)
	if int(client.get("refused_wood", -1)) != 24 or int(client.get("wood", -1)) != 0:
		return false
	if int(host.get("wood", -1)) != 0:
		return false
	if not _same_place(client, host):
		return false
	var builder := _peer_id(client)
	return (
		builder > 1
		and _tower_count(host) == 1
		and _owner_named(host, "tower_wood") == builder
		and _owner_named(host, "castle") == 1
		and _flag_points(host, builder)
		and _flag_points(client, builder)
	)


func _test_tower_capture_two_players() -> int:
	## Seed 7. The host abandons one attempt, then builds 4 s of progress.
	## A joiner sees that progress. Two more ticks hand the tower to the host.
	## About 5 s alone; stress runs it at the job's tier.
	print("-- test_tower_capture_two_players")
	var session := _open("capture")
	if session.is_empty():
		return 1
	var fail := 0
	var read: Callable = session["read"]
	var launch: Callable = session["launch"]
	var wait_for: Callable = session["wait_for"]
	if not await wait_for.call(func() -> bool: return read.call(0).get("ready", false), 30000):
		printerr("FAIL tower_capture_two_players: the host did not start: %s" % read.call(0))
		fail = 1
	else:
		launch.call(false, "capture")
		if not await wait_for.call(
			func() -> bool:
				var builder := _peer_id(read.call(1))
				return (
					read.call(1).get("aside", false)
					and builder > 1
					and _owner_named(read.call(0), "tower_wood") == builder
					and _same_place(read.call(1), read.call(0))
				),
			30000
		):
			printerr(
				(
					"FAIL tower_capture_two_players: tower was not built: host %s client %s"
					% [read.call(0), read.call(1)]
				)
			)
			fail = 1
		else:
			var cap := FileAccess.open(session["outs"][0] + ".capture", FileAccess.WRITE)
			cap.store_string("8,0.5,abandon_first")
			cap.close()
			if not await wait_for.call(
				func() -> bool:
					var builder := _peer_id(read.call(1))
					return (
						_progress_is(read.call(0), 4.0)
						and _progress_is(read.call(1), 4.0)
						and _owner_named(read.call(0), "tower_wood") == builder
						and _owner_named(read.call(1), "tower_wood") == builder
					),
				15000
			):
				printerr(
					(
						"FAIL tower_capture_two_players: after 8 ticks host %s client %s"
						% [read.call(0), read.call(1)]
					)
				)
				fail = 1
			else:
				for i in [0, 1]:
					if read.call(i).get("capture_cues", -1) != 0:
						printerr("FAIL tower capture cue: peer %d played before capture" % i)
						fail = 1
				launch.call(false, "watch")
				if not await wait_for.call(
					func() -> bool:
						var builder := _peer_id(read.call(1))
						return (
							read.call(2).get("ready", false)
							and _progress_is(read.call(2), 4.0)
							and _owner_named(read.call(2), "tower_wood") == builder
							and _same_place(read.call(2), read.call(0))
						),
					30000
				):
					printerr(
						(
							"FAIL tower_capture_two_players: late joiner progress %s host %s"
							% [read.call(2), read.call(0)]
						)
					)
					fail = 1
				else:
					if read.call(2).get("capture_cues", -1) != 0:
						printerr("FAIL tower capture cue: the joining peer played on sync")
						fail = 1
					var more := FileAccess.open(
						session["outs"][0] + ".capture_more", FileAccess.WRITE
					)
					more.store_string("2,0.5")
					more.close()
					if not await wait_for.call(func() -> bool: return _captured(read), 15000):
						printerr(
							(
								"FAIL tower_capture_two_players: after capture host %s client %s joiner %s"
								% [read.call(0), read.call(1), read.call(2)]
							)
						)
						fail = 1
					else:
						for i in [0, 1, 2]:
							var cues: int = read.call(i).get("capture_cues", -1)
							if cues != 1:
								printerr(
									"FAIL tower capture cue: peer %d played %d times" % [i, cues]
								)
								fail = 1
		for i in session["outs"].size():
			if (
				not read.call(i).get("errors", []).is_empty()
				or str(read.call(i).get("place_error", "")) != ""
			):
				printerr(
					(
						"FAIL tower_capture_two_players: peer %d errors %s place %s"
						% [i, read.call(i).get("errors", []), read.call(i).get("place_error", "")]
					)
				)
				fail = 1
	await _close(session)
	if fail == 0:
		print("PASS test_tower_capture_two_players")
	return fail


func _captured(read: Callable) -> bool:
	for i in 3:
		var data: Dictionary = read.call(i)
		if not _progress_is(data, 0.0) or _owner_named(data, "tower_wood") != 1:
			return false
		if _owner_named(data, "castle") != 1:
			return false
	return _same_place(read.call(1), read.call(0)) and _same_place(read.call(2), read.call(0))


func _progress_is(data: Dictionary, want: float) -> bool:
	var id := _id_named(data, "tower_wood")
	if id < 0:
		return false
	for row in data.get("capture", []):
		if int(row[0]) == id:
			return (
				is_equal_approx(float(row[3]), want)
				and int(row[1]) == _owner_named(data, "tower_wood")
			)
	return false


func _same_place(a: Dictionary, b: Dictionary) -> bool:
	return _keys(a) == _keys(b) and not _keys(a).is_empty()


func _peer_id(data: Dictionary) -> int:
	return int(str(data.get("id", "0")))


func _flag_points(data: Dictionary, builder: int) -> bool:
	## The host owns its castle. The builder owns a castle and the new tower.
	var scores: Dictionary = data.get("points", {})
	return (
		int(scores.get("1", -1)) == Points.FLAGS_HELD_POINTS
		and int(scores.get(str(builder), -1)) == Points.FLAGS_HELD_POINTS * 2
	)


func _same_points(a: Dictionary, b: Dictionary) -> bool:
	var left: Dictionary = a.get("points", {})
	var right: Dictionary = b.get("points", {})
	if right.is_empty():
		return false
	for peer_id in right:
		if int(left.get(str(peer_id), -1)) != int(right[peer_id]):
			return false
	return true


func _keys(data: Dictionary) -> Array:
	var rows := []
	for entry in data.get("placements", []):
		rows.append("%s:%s:%s:%s:%s" % [entry[0], entry[1], entry[2], entry[3], entry[4]])
	rows.sort()
	return rows


func _id_named(data: Dictionary, structure_name: String) -> int:
	for entry in data.get("placements", []):
		if str(entry[1]) == structure_name:
			return int(entry[0])
	return -1


func _owner_named(data: Dictionary, structure_name: String) -> int:
	for entry in data.get("placements", []):
		if str(entry[1]) == structure_name:
			return int(entry[2])
	return -1


func _tower_count(data: Dictionary) -> int:
	var n := 0
	for entry in data.get("placements", []):
		if str(entry[1]) == "tower_wood":
			n += 1
	return n


func _open(mode: String) -> Dictionary:
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL tower sync found no free UDP port")
		return {}
	var dir := make_probe_dir("tower_sync_%s_%d_%d" % [mode, OS.get_process_id(), port])
	var params := _spawn_params(SEED, 0.0)
	var saved := MapSave.save_world(
		WorldSave.new(params), "test_tower_%s_%d_%d" % [mode, OS.get_process_id(), port]
	)
	if saved["error"] != "":
		printerr("FAIL tower sync could not save the map: %s" % saved["error"])
		return {}
	var watch := dir.path_join("demolition.json") if mode == "place" else ""
	var outs: Array[String] = []
	var probes: Array[Dictionary] = []
	var launch := func(as_host: bool, peer_mode: String) -> void:
		outs.append(dir.path_join("p%d.json" % outs.size()))
		var args: Array = ["--port=%d" % port, "--mode=" + peer_mode]
		if not watch.is_empty():
			args.append("--demolish-watch=" + watch)
		if as_host:
			args.append("--host")
			args.append("--save=" + ProjectSettings.globalize_path(saved["path"]))
		probes.append(spawn_probe(PROBE, outs[-1], args))
	var read := read_probe_at.bind(probes)
	var wait_for := wait_until
	launch.call(true, mode)
	return {
		"dir": dir,
		"watch": watch,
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
