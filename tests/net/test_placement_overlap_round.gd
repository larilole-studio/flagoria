extends "res://tests/helpers/test_helpers.gd"


func _test_placement_overlap_two_players() -> int:
	print("-- test_placement_overlap_two_players")
	var params := MapGenParams.make_defaults()
	params.altitude_seed = 11
	params.moisture_seed = 11
	params.temperature_seed = 11
	params.items_seed = 11
	params.biome_seed = 11
	params.biome_frequency = 0.0
	var session := saved_probe_session(
		"placement_overlap_two_players", "res://tests/placement_overlap_probe.gd", params, []
	)
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	launch.call(session["host_args"])
	launch.call([])
	var finished := await wait_until(
		func() -> bool: return not read.call(1).is_empty() or read.call(0).has("error"), 24000
	)
	var result: Dictionary = read.call(1)
	var passed: bool = (
		finished
		and result.get("empty", false)
		and result.get("host_empty", false)
		and result.get("wood") == 500
		and result.get("errors", []).is_empty()
	)
	if passed:
		print("PASS test_placement_overlap_two_players: client tower refused without a charge")
	else:
		printerr(
			"FAIL test_placement_overlap_two_players: host %s client %s" % [read.call(0), result]
		)
	await close_probe_session(session)
	return int(not passed)
