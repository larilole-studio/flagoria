extends "res://tests/helpers/test_helpers.gd"

const STATE_PROBE := "res://tests/late_join_state_probe.gd"
const WAIT_MS := 12000


func _test_late_join_state() -> int:
	var session := saved_probe_session("late_join_state", STATE_PROBE, seeded_params(), [])
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	launch.call(session["host_args"])
	launch.call([])
	var staged := await wait_until(func() -> bool: return read.call(0).has("stage"), WAIT_MS)
	var stage: Dictionary = read.call(0)
	var failures := 0
	if not staged or stage.get("stage") != "ready":
		printerr("FAIL late join fixture: ", stage, " first peer: ", read.call(1))
		failures += 1
	else:
		launch.call(["--late"])
		failures += await compare_join(read)
	await close_probe_session(session)
	return failures


func _test_multiplayer_world_save_restart() -> int:
	print("-- test_multiplayer_world_save_restart")
	var session := saved_probe_session(
		"multiplayer_world_save_restart", STATE_PROBE, seeded_params(), ["--save-cycle"]
	)
	if session.is_empty():
		return 1
	var failures := await run_save_restart(session)
	for i in session["probes"].size():
		var read: Callable = session["read"]
		var result: Dictionary = read.call(i)
		if not result.get("errors", []).is_empty() or not result.get("error", "").is_empty():
			printerr(
				"FAIL save/restart peer %d: %s %s" % [i, result.get("error"), result.get("errors")]
			)
			failures += 1
	await close_probe_session(session)
	return failures


func run_save_restart(session: Dictionary) -> int:
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	launch.call(session["host_args"])
	launch.call([])
	var saved: Dictionary = await wait_result(session["probes"][0], WAIT_MS)
	if not saved.get("saved", false) or saved.get("peers") != 1:
		printerr("FAIL save/restart: host did not save with one client connected")
		return 1
	var original_host: Dictionary = session["probes"][0]
	await stop_probes([original_host], 3000)
	if OS.is_process_running(original_host["pid"]):
		printerr("FAIL save/restart: original host did not exit")
		return 1
	original_host["pid"] = -1
	launch.call(session["host_args"] + ["--reload"])
	var reloaded: Dictionary = await wait_result(session["probes"][2], WAIT_MS)
	if not reloaded.has("loaded"):
		printerr("FAIL save/restart: replacement host did not load the save")
		return 1
	var failures := compare_saved_rows("host reload", saved["state"], reloaded["loaded"])
	var elapsed: Array = reloaded["loaded"]["production"].map(
		func(row: Array) -> float: return row[3]
	)
	elapsed.sort()
	if elapsed != [7.25, 11.5]:
		printerr("FAIL save/restart: production phase fixture missing: ", elapsed)
		failures += 1
	if saved["player"] != reloaded["player"]:
		printerr("FAIL save/restart host player: ", saved["player"], " versus ", reloaded["player"])
		failures += 1
	launch.call(["--late"])
	if not await wait_until(func() -> bool: return read.call(2).has("late"), WAIT_MS):
		printerr("FAIL save/restart: fresh client did not join the loaded world")
		return failures + 1
	var late: Dictionary = read.call(3)
	failures += compare_saved_rows("late client", read.call(2)["late"], late["late"])
	if not reloaded["loaded"]["buildings"].all(
		func(row: Array) -> bool: return row in late["late"]["buildings"]
	):
		printerr("FAIL save/restart: a saved building disappeared after the fresh join")
		failures += 1
	var first: Dictionary = read.call(1)["before"]
	if (
		late["player"]["wood"] != 0
		or late["player"]["stone"] != 0
		or late["player"]["position"] == first["position"]
	):
		printerr("FAIL save/restart: fresh peer inherited client progress")
		failures += 1
	if (
		not publish_probe_command(session["probes"][1]["out"] + ".rejoin", "rejoin")
		or not await wait_until(func() -> bool: return read.call(2).has("rejoined"), WAIT_MS)
	):
		printerr("FAIL save/restart: original client did not rejoin the replacement host")
		return failures + 1
	var rejoined: Dictionary = read.call(1)
	failures += compare_saved_rows(
		"rejoining client", read.call(2)["rejoined"], rejoined["rejoined"]
	)
	failures += check_returning_player(rejoined)
	failures += check_returning_castle(saved["state"]["buildings"], rejoined)
	return failures


func compare_saved_rows(stage: String, expected: Dictionary, actual: Dictionary) -> int:
	var failures := 0
	for feature in expected:
		var host_rows := JSON.stringify(expected[feature])
		var peer_rows := JSON.stringify(actual.get(feature))
		if host_rows != peer_rows:
			printerr(
				(
					"FAIL save/restart %s %s: expected %s got %s"
					% [stage, feature, host_rows, peer_rows]
				)
			)
			failures += 1
		else:
			print("PASS save/restart %s %s %s" % [stage, feature, host_rows.sha256_text()])
	return failures


func check_returning_player(result: Dictionary) -> int:
	var before: Dictionary = result["before"]
	var after: Dictionary = result["player"]
	if before["wood"] != 17 or before["stone"] != 9:
		printerr("FAIL save/restart: client inventory fixture was missing: ", before)
		return 1
	var failures := 0
	for field in ["position", "wood", "stone"]:
		if before[field] != after[field]:
			printerr(
				(
					"FAIL save/restart returning client %s: %s -> %s"
					% [field, before[field], after[field]]
				)
			)
			failures += 1
	return failures


func check_returning_castle(saved_buildings: Array, result: Dictionary) -> int:
	var old_peer := int(result["before_peer"])
	var new_peer := int(result["peer"])
	for row: Array in saved_buildings:
		if row[5] and int(row[1]) == old_peer:
			var placement_id := int(row[4])
			for restored: Array in result["rejoined"]["buildings"]:
				if int(restored[4]) != placement_id:
					continue
				var restored_owner := int(restored[1])
				if restored_owner != new_peer:
					print(
						(
							"GAP save/restart returning castle %d owner: %d, expected %d"
							% [placement_id, restored_owner, new_peer]
						)
					)
				return 0
			printerr("FAIL save/restart: the returning client's castle disappeared")
			return 1
	printerr("FAIL save/restart: the returning client's castle fixture was missing")
	return 1


func seeded_params() -> MapGenParams:
	var params := MapGenParams.make_defaults()
	params.altitude_seed = 11
	params.moisture_seed = 11
	params.temperature_seed = 11
	params.items_seed = 11
	params.biome_seed = 11
	params.day_night_cycle = true
	return params


func compare_join(read: Callable) -> int:
	await wait_until(
		func() -> bool: return read.call(0).has("state") and read.call(2).has("state"), WAIT_MS
	)
	var host: Dictionary = read.call(0)
	var late: Dictionary = read.call(2)
	var expected: Dictionary = host.get("state", {})
	var actual: Dictionary = late.get("state", {})
	if expected.is_empty() or actual.is_empty():
		printerr("FAIL late join snapshots: host keys ", host.keys(), " late keys ", late.keys())
		return 1
	var failures := 0
	for feature in expected:
		var host_rows := JSON.stringify(expected[feature])
		var late_rows := JSON.stringify(actual.get(feature))
		if host_rows != late_rows:
			printerr("FAIL late join %s: host %s late %s" % [feature, host_rows, late_rows])
			failures += 1
		else:
			print("PASS late join %s %s" % [feature, host_rows.sha256_text()])
	var clock_gap := absf(float(host["clock"]) - float(late["clock"]))
	if minf(clock_gap, DayNight.CYCLE_SECONDS - clock_gap) > 2.0:
		printerr(
			"FAIL late join day/night: host clock ", host["clock"], " late clock ", late["clock"]
		)
		failures += 1
	for i in 3:
		var errors: Array = read.call(i).get("errors", [])
		if not errors.is_empty():
			printerr("FAIL late join peer %d: %s" % [i, errors])
			failures += 1
	return failures
