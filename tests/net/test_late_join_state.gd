extends "res://tests/helpers/test_helpers.gd"

const STATE_PROBE := "res://tests/late_join_state_probe.gd"
const WAIT_MS := 12000
const STARTUP_MS := 20000


func _test_late_join_state() -> int:
	var options: Array[String] = []
	if OS.get_environment("FLAGORIA_LATE_JOIN_REGEN") != "0":
		options.append("--regen-after-publication")
	var session := saved_probe_session("late_join_state", STATE_PROBE, seeded_params(), options)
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
	if not saved.get("named_progress", false) or saved.get("peers") != 1:
		printerr("FAIL save/restart: host did not save progress under the client's username")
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
	var original_owner: int = int(read.call(1)["before_peer"])
	var parked := parked_owner(saved["state"], reloaded["loaded"], original_owner)
	var failures := 0
	var expected_appearances := {
		1: {"color": "red", "emblem": "none"},
		original_owner: {"color": "blue", "emblem": "custom:0000000000081"},
	}
	for row: Array in saved["state"]["buildings"]:
		var owner := int(row[1])
		if row[5] and row.back() == expected_appearances.get(owner):
			expected_appearances.erase(owner)
	if not expected_appearances.is_empty():
		printerr(
			"FAIL save/restart: the starting castles did not receive their selected appearances"
		)
		failures += 1
	if parked <= 2147483647:
		printerr(
			"FAIL save/restart: the returning castle is claimable by a live peer while offline"
		)
		failures += 1
	var expected := with_owner(saved["state"], original_owner, parked)
	failures += compare_saved_rows("host reload", expected, reloaded["loaded"])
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
	if not await wait_until(func() -> bool: return read.call(2).has("foreign_refused"), WAIT_MS):
		printerr("FAIL save/restart: fresh client did not try the returning owner's gate")
		return failures + 1
	if not read.call(2)["foreign_refused"]:
		printerr(
			"FAIL save/restart: fresh client's gate request changed the returning owner's gate"
		)
		failures += 1
	var late: Dictionary = read.call(3)
	if late.get("appearance") != {"color": "gold", "emblem": "none"}:
		printerr("FAIL save/restart: unsupported appearance did not use the free default")
		failures += 1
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
		or not late["charted"].is_empty()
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
	failures += check_returning_map(saved, rejoined, read.call(2))
	failures += check_returning_castle(saved["state"]["buildings"], rejoined)
	failures += await check_live_and_late_ownership(session, rejoined)
	return failures


func check_returning_map(saved: Dictionary, rejoined: Dictionary, host: Dictionary) -> int:
	var before: Dictionary = rejoined["charted_before"]
	if before.size() < 2:
		printerr("FAIL save/restart: returning client chart fixture was missing")
		return 1
	var failures := 0
	if before != rejoined["charted_after"]:
		printerr("FAIL save/restart: returning client explored set changed")
		failures += 1
	var paid: Dictionary = saved["paid_chunks"].duplicate()
	for chunk in paid:
		if int(paid[chunk]) == int(rejoined["before_peer"]):
			paid[chunk] = rejoined["peer"]
	if paid.is_empty() or paid != host["paid_chunks"] or host["discovery_repaid"]:
		printerr("FAIL save/restart: returning client discovery set changed")
		failures += 1
	if rejoined["score"] != Points.DISCOVERY_POINTS:
		printerr("FAIL save/restart: returning client discovery score changed")
		failures += 1
	return failures


func parked_owner(before: Dictionary, loaded: Dictionary, original_owner: int) -> int:
	for row: Array in before["buildings"]:
		if row[5] and int(row[1]) == original_owner:
			for restored: Array in loaded["buildings"]:
				if row[4] == restored[4]:
					return int(restored[1])
	return 0


func with_owner(snapshot: Dictionary, original: int, parked: int) -> Dictionary:
	var remapped := snapshot.duplicate(true)
	for kind in ["buildings", "soldiers", "walls"]:
		for row: Array in remapped[kind]:
			if row[1] is float and int(row[1]) == original:
				row[1] = float(parked)
	return remapped


func check_live_and_late_ownership(session: Dictionary, rejoined: Dictionary) -> int:
	var read: Callable = session["read"]
	var launch: Callable = session["launch"]
	if not await wait_until(func() -> bool: return read.call(3).has("live"), WAIT_MS):
		printerr("FAIL save/restart: the connected observer did not receive the owner change")
		return 1
	var failures := compare_saved_rows(
		"live owner update", rejoined["rejoined"], read.call(3)["live"]
	)
	if (
		not publish_probe_command(session["probes"][1]["out"] + ".gate", "open")
		or not await wait_until(func() -> bool: return read.call(2).get("opened", false), WAIT_MS)
	):
		printerr("FAIL save/restart: the returning owner could not open the saved gate")
		return failures + 1
	launch.call(["--observer"])
	if not await wait_until(func() -> bool: return read.call(2).has("observer"), WAIT_MS):
		printerr("FAIL save/restart: the late observer did not receive the rebound world")
		return failures + 1
	return (
		failures
		+ compare_saved_rows(
			"late owner snapshot", read.call(2)["observer"], read.call(4)["observer"]
		)
	)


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
	var original_owner := int(result["before_peer"])
	var returning_owner := int(result["peer"])
	var original := saved_buildings.filter(
		func(row: Array) -> bool: return row[5] and int(row[1]) == original_owner
	)
	var restored: Array = result["rejoined"]["buildings"].filter(
		func(row: Array) -> bool: return row[5] and int(row[1]) == returning_owner
	)
	if original.size() != 1 or restored.size() != 1 or original[0][4] != restored[0][4]:
		printerr("FAIL save/restart: returning castle did not retain its placement ID and owner")
		return 1
	return 0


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
	var joined := await wait_until(
		func() -> bool:
			var late: Dictionary = read.call(2)
			return late.has("joined") or late.has("state") or late.has("error"),
		STARTUP_MS
	)
	if not joined or read.call(2).has("error"):
		printerr("FAIL late join startup: ", read.call(2))
		return 1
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
	else:
		print("PASS late join day/night: host clock ", host["clock"], " late clock ", late["clock"])
	for i in 3:
		var errors: Array = read.call(i).get("errors", [])
		if not errors.is_empty():
			printerr("FAIL late join peer %d: %s" % [i, errors])
			failures += 1
	return failures
