extends "res://tests/helpers/test_helpers.gd"


func _test_void_placement_two_players() -> int:
	print("-- test_void_placement_two_players")
	var session := saved_probe_session(
		"void_placement_two_players",
		"res://tests/void_placement_probe.gd",
		_spawn_params(11, 0.0),
		[]
	)
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	var read: Callable = session["read"]
	launch.call(session["host_args"])
	launch.call([])
	var passed := await wait_until(
		func() -> bool: return read.call(1).has("corrected") or read.call(1).has("error"), 24000
	)
	var result: Dictionary = read.call(1)
	passed = passed and result.get("corrected", false) and result.get("no_placement", false)
	if passed:
		print("PASS test_void_placement_two_players: client placement refused and pose corrected")
	else:
		printerr("FAIL test_void_placement_two_players: host %s client %s" % [read.call(0), result])
	await close_probe_session(session)
	return int(not passed)
