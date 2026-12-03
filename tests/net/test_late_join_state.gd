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
