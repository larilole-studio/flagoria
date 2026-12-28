extends "res://tests/helpers/test_helpers.gd"
## A client-built tower shoots the host inside 80 px and not outside (#37).
## Seed 11. State waits only. About 8–12 s per run; stress runs it at the job's tier.

const PROBE := "res://tests/tower_gun_probe.gd"
const SEED := 11


func _test_tower_gun_two_players() -> int:
	## The client places a tower with the existing request. The host, pinned
	## inside 80 px, loses health on both peers. Outside range, health stays.
	## The client's own health stays full. A late joiner sees the health.
	## The probe stops regen so the hit is still there when a slow joiner is ready.
	## Time cost: ~10 s per run.
	print("-- test_tower_gun_two_players")
	var session := _open()
	if session.is_empty():
		return 1
	var fail := 0
	var read: Callable = session["read"]
	var launch: Callable = session["launch"]
	var wait_for: Callable = session["wait_for"]
	if not await wait_for.call(func() -> bool: return read.call(0).get("ready", false), 30000):
		printerr("FAIL tower_gun_two_players: the host did not start: %s" % read.call(0))
		fail = 1
	else:
		launch.call(false, "place")
		if not await wait_for.call(func() -> bool: return _client_stood(read), 30000):
			printerr(
				(
					"FAIL tower_gun_two_players: the host did not see the client at the spot: host %s client %s"
					% [read.call(0), read.call(1)]
				)
			)
			fail = 1
		else:
			var go := FileAccess.open(session["outs"][1] + ".go", FileAccess.WRITE)
			go.store_string("go")
			go.close()
			if not await wait_for.call(func() -> bool: return _tower_up(read), 20000):
				printerr(
					(
						"FAIL tower_gun_two_players: the tower was not placed: host %s client %s"
						% [read.call(0), read.call(1)]
					)
				)
				fail = 1
			else:
				var phase := FileAccess.open(session["outs"][0] + ".phase", FileAccess.WRITE)
				phase.store_string("in")
				phase.close()
				if not await wait_for.call(func() -> bool: return _shot(read), 15000):
					printerr(
						(
							"FAIL tower_gun_two_players: no shared hit inside range: host %s client %s"
							% [read.call(0), read.call(1)]
						)
					)
					fail = 1
				else:
					var hurt := int(read.call(0).get("host_health", -1))
					var out := FileAccess.open(session["outs"][0] + ".phase", FileAccess.WRITE)
					out.store_string("out")
					out.close()
					if not await wait_for.call(func() -> bool: return _held(read, hurt), 15000):
						printerr(
							(
								"FAIL tower_gun_two_players: health did not stay outside range: host %s client %s"
								% [read.call(0), read.call(1)]
							)
						)
						fail = 1
					else:
						fail += await _check_raider(session)
						fail += await _check_soldier(session)
						launch.call(false, "watch")
						if not await wait_for.call(
							func() -> bool: return _joiner_sees(read, hurt), 30000
						):
							printerr(
								(
									"FAIL tower_gun_two_players: the late joiner does not see the health: host %s joiner %s"
									% [read.call(0), read.call(2)]
								)
							)
							fail = 1
		for i in session["outs"].size():
			var row: Dictionary = read.call(i)
			if not row.get("errors", []).is_empty() or str(row.get("place_error", "")) != "":
				printerr(
					(
						"FAIL tower_gun_two_players: peer %d errors %s place %s"
						% [i, row.get("errors", []), row.get("place_error", "")]
					)
				)
				fail = 1
			if i == 1 and int(row.get("self_health", -1)) != 6:
				printerr(
					(
						"FAIL tower_gun_two_players: the builder's health is %s, want 6"
						% row.get("self_health", -1)
					)
				)
				fail = 1
	await _close(session)
	if fail == 0:
		print("PASS test_tower_gun_two_players")
	return fail


func _client_stood(read: Callable) -> bool:
	var host: Dictionary = read.call(0)
	var client: Dictionary = read.call(1)
	if not client.get("ready", false) or client.get("want", []).size() < 2:
		return false
	var cid := str(client.get("id", ""))
	var seen = host.get("players", {}).get(cid)
	if seen == null:
		return false
	return (
		Vector2(seen[0], seen[1]).distance_to(Vector2(client["want"][0], client["want"][1])) <= 4.0
	)


func _test_ballista_placement_two_players() -> int:
	print("-- test_ballista_placement_two_players")
	var session := _open(true)
	if session.is_empty():
		return 1
	var read: Callable = session["read"]
	var launch: Callable = session["launch"]
	launch.call(false, "ballista")
	var correct := await wait_until(_client_stood.bind(read), 30000)
	if correct:
		publish_probe_command(session["outs"][1] + ".go", "go")
		correct = await wait_until(
			func() -> bool: return _ballista_seen(read, 2) and read.call(1).get("stone") == 0, 15000
		)
	if correct:
		publish_probe_command(session["outs"][1] + ".upgrade", "1")
		correct = await wait_until(_upgrade_seen.bind(read, 2, 1), 8000)
	if correct:
		publish_probe_command(session["outs"][1] + ".upgrade", "2")
		correct = await wait_until(_upgrade_seen.bind(read, 2, 2), 8000)
	# Each peer must apply the previous purchase before sending the next one.
	# Observe public placement state so a missed RPC cannot be masked by the join snapshot.
	for upgrade in range(3, 15):
		if not correct:
			break
		publish_probe_command(session["outs"][1] + ".upgrade", str(upgrade))
		correct = await wait_until(_tower_level_seen.bind(read, 2, upgrade), 8000)
	if correct:
		launch.call(false, "watch")
		correct = await wait_until(_upgrade_seen.bind(read, 3, 14), 25000)
	if not correct:
		for i in session["outs"].size():
			printerr("FAIL ballista_placement_two_players: peer %d %s" % [i, read.call(i)])
	await _close(session)
	return 0 if correct else 1


func _ballista_seen(read: Callable, count: int) -> bool:
	var client: Dictionary = read.call(1)
	var id := int(str(client.get("id", "0")))
	if id <= 1:
		return false
	for i in count:
		var peer: Dictionary = read.call(i)
		if (
			not peer.get("ready", false)
			or peer.get("ballista_owner") != id
			or peer.get("preview_range") != 88.0
			or peer.get("errors", []) != []
			or not peer.get("place_error", "").is_empty()
		):
			return false
	return true


func _tower_level_seen(read: Callable, count: int, upgrade: int) -> bool:
	if not _ballista_seen(read, count):
		return false
	for i in count:
		if read.call(i).get("ballista_upgrade") != upgrade:
			return false
	return true


func _upgrade_seen(read: Callable, count: int, upgrade: int) -> bool:
	if not _tower_level_seen(read, count, upgrade):
		return false
	var client: Dictionary = read.call(1)
	if upgrade >= 2 and not client.get("client_tooltip_dismissed", false):
		return false
	var remaining := Vector2i(20, 16) if upgrade == 1 else Vector2i.ZERO
	if Vector2i(int(client.get("wood", -1)), int(client.get("stone", -1))) != remaining:
		return false
	var hp: int = {1: 60, 2: 104, 14: 392}[upgrade]
	var reach: float = {1: 104.0, 2: 136.0, 14: 232.0}[upgrade]
	for i in count:
		var peer: Dictionary = read.call(i)
		if (
			peer.get("ballista_hp") != hp
			or peer.get("ballista_range") != reach
			or peer.get("ballista_look") != (upgrade == 2)
		):
			return false
	return true


func _tower_up(read: Callable) -> bool:
	var host: Dictionary = read.call(0)
	var client: Dictionary = read.call(1)
	var cid := int(str(client.get("id", "0")))
	return (
		cid > 1
		and int(host.get("tower_owner", -1)) == cid
		and int(client.get("tower_owner", -1)) == cid
		and int(client.get("self_health", -1)) == 6
		and int(host.get("host_health", -1)) == 6
		and host.get("preview_range") == 88.0
		and client.get("preview_range") == 88.0
	)


func _shot(read: Callable) -> bool:
	var host: Dictionary = read.call(0)
	var client: Dictionary = read.call(1)
	var hp := int(host.get("host_health", -1))
	return (
		hp >= 0
		and hp < 6
		and int(client.get("host_health", -1)) == hp
		and int(client.get("self_health", -1)) == 6
	)


func _held(read: Callable, hurt: int) -> bool:
	var host: Dictionary = read.call(0)
	var client: Dictionary = read.call(1)
	var hp := int(host.get("host_health", -1))
	return (
		bool(host.get("held", false))
		and not bool(host.get("dropped_outside", false))
		and hp >= hurt
		and int(client.get("host_health", -1)) == hp
		and int(client.get("self_health", -1)) == 6
		and not (host.get("arrow_path", []) as Array).is_empty()
		and host.get("arrow_path") == client.get("arrow_path")
		and host.get("arrow_cleared", false)
		and client.get("arrow_cleared", false)
		and host.get("impact_seen", false)
		and client.get("impact_seen", false)
	)


func _joiner_sees(read: Callable, hurt: int) -> bool:
	if read.call(2).is_empty():
		return false
	var host: Dictionary = read.call(0)
	var joiner: Dictionary = read.call(2)
	var hp := int(host.get("host_health", -1))
	return (
		joiner.get("ready", false)
		and hp < 6
		and hp >= hurt
		and int(joiner.get("host_health", -1)) == hp
		and joiner.get("witness", false)
		and int(joiner.get("raider_hp", -2)) == -1
		and joiner.get("arrow_path") != host.get("arrow_path")
		and host.get("late_arrow_seen", false)
		and read.call(1).get("late_arrow_seen", false)
		and joiner.get("late_arrow_seen", false)
		and host.get("late_impact_seen", false)
		and read.call(1).get("late_impact_seen", false)
		and joiner.get("late_impact_seen", false)
		and joiner.get("preview_range") == 88.0
		and joiner.get("soldier_hp", -2) == -1
	)


func _check_raider(session: Dictionary) -> int:
	# The client must receive both the full-health spawn and the two HP changes
	# before the authority despawns this mob. The witness remains for late join.
	var read: Callable = session["read"]
	var wait_for: Callable = session["wait_for"]
	var phase_path: String = session["outs"][0] + ".phase"
	var wait_phase := FileAccess.open(phase_path, FileAccess.WRITE)
	wait_phase.store_string("mob_wait")
	wait_phase.close()
	if not await wait_for.call(
		func() -> bool:
			return read.call(0).get("raider_hp") == 2 and read.call(1).get("raider_hp") == 2,
		10000
	):
		printerr("FAIL tower_gun_two_players: missing full-health raider on host or client")
		return 1
	var walk_phase := FileAccess.open(phase_path, FileAccess.WRITE)
	walk_phase.store_string("mob_walk")
	walk_phase.close()
	if not await wait_for.call(
		func() -> bool: return _raider_defeated(read.call(0)) and _raider_defeated(read.call(1)),
		10000
	):
		printerr(
			(
				"FAIL tower_gun_two_players: raider defeat host %s client %s"
				% [read.call(0), read.call(1)]
			)
		)
		return 1
	return 0


func _raider_defeated(peer: Dictionary) -> bool:
	return peer.get("raider_hp") == -1 and peer.get("raider_hurt") and peer.get("raider_dying")


func _check_soldier(session: Dictionary) -> int:
	var read: Callable = session["read"]
	var wait_for: Callable = session["wait_for"]
	var path: String = session["outs"][0] + ".phase"
	publish_probe_command(path, "soldier_wait")
	if not await wait_for.call(
		func() -> bool:
			return read.call(0).get("soldier_hp") == 6 and read.call(1).get("soldier_hp") == 6,
		10000
	):
		printerr("FAIL tower soldier spawn: host %s client %s" % [read.call(0), read.call(1)])
		return 1
	publish_probe_command(path, "soldier_walk")
	if not await wait_for.call(
		func() -> bool: return _soldier_defeated(read.call(0)) and _soldier_defeated(read.call(1)),
		15000
	):
		printerr("FAIL tower soldier defeat: host %s client %s" % [read.call(0), read.call(1)])
		return 1
	return 0


func _soldier_defeated(peer: Dictionary) -> bool:
	return peer.get("soldier_hp") == -1 and peer.get("soldier_hurt") and peer.get("soldier_dying")


func _open(tower_upgrade := false) -> Dictionary:
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL tower gun found no free UDP port")
		return {}
	var dir := make_probe_dir("tower_gun_%d_%d" % [OS.get_process_id(), port])
	var params := _spawn_params(SEED, 0.0)
	var saved := MapSave.save_world(
		WorldSave.new(params), "test_tower_gun_%d_%d" % [OS.get_process_id(), port]
	)
	if saved["error"] != "":
		printerr("FAIL tower gun could not save the map: %s" % saved["error"])
		return {}
	var outs: Array[String] = []
	var probes: Array[Dictionary] = []
	var shot_dir := OS.get_environment("FLAGORIA_TOWER_ARROW_SHOTS")
	var soldier_shot_dir := OS.get_environment("FLAGORIA_TOWER_SOLDIER_SHOTS")
	var ballista_shot_dir := OS.get_environment("FLAGORIA_BALLISTA_SHOTS")
	var upgrade_shot_dir := OS.get_environment("FLAGORIA_UPGRADE_SHOTS")
	var launch := func(as_host: bool, peer_mode: String) -> void:
		outs.append(dir.path_join("p%d.json" % outs.size()))
		var args: Array = ["--port=%d" % port, "--mode=" + peer_mode]
		if as_host:
			args.append("--host")
			if tower_upgrade:
				args.append("--tower-upgrade")
			args.append("--save=" + ProjectSettings.globalize_path(saved["path"]))
		var display := not ballista_shot_dir.is_empty() or not upgrade_shot_dir.is_empty()
		if not ballista_shot_dir.is_empty():
			args.append("--ballista-shot=" + ballista_shot_dir.path_join(peer_mode + ".png"))
		if not upgrade_shot_dir.is_empty():
			args.append("--upgrade-shot=" + upgrade_shot_dir.path_join(peer_mode + ".png"))
		if peer_mode != "watch":
			if not shot_dir.is_empty():
				args.append("--arrow-shot=" + shot_dir.path_join(peer_mode + ".png"))
			if not soldier_shot_dir.is_empty():
				args.append("--soldier-shot=" + soldier_shot_dir.path_join(peer_mode + ".png"))
			display = display or not shot_dir.is_empty() or not soldier_shot_dir.is_empty()
		probes.append(spawn_probe(PROBE, outs[-1], args, display))
	var read := read_probe_at.bind(probes)
	var wait_for := wait_until
	launch.call(true, "host")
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
