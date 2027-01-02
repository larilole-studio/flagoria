extends "res://tests/run_tests.gd"


func _find_test_files(_dir: String) -> Array[String]:
	return []


func _test_leak_after_success() -> int:
	return _leave_match_state(0)


func _test_defaults_after_success() -> int:
	return _check_defaults("success")


func _test_leak_after_failure() -> int:
	return _leave_match_state(1)


func _test_defaults_after_failure() -> int:
	return _check_defaults("failure")


func _leave_match_state(result: int) -> int:
	root.get_node("MapGen").params.altitude_seed = 123456
	Tuning.set_value(&"soldiers.training_wood", 12.0)
	LandScore.range_cells = 9
	LandScore.enabled = false
	return result


func _check_defaults(previous_result: String) -> int:
	var params: MapGenParams = root.get_node("MapGen").params
	if (
		params.altitude_seed != 0
		or not Tuning.overrides().is_empty()
		or LandScore.range_cells != 5
		or not LandScore.enabled
	):
		printerr("FAIL match defaults after " + previous_result)
		return 1
	print("PASS match defaults after " + previous_result)
	return 0
