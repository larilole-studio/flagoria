extends RefCounted

var tree: SceneTree


func _test_runner_match_state() -> int:
	var args := PackedStringArray(
		[
			"--headless",
			"--path",
			ProjectSettings.globalize_path("res://"),
			"--quit-after",
			"120",
			"--script",
			"res://tests/fixtures/runner_match_state_probe.gd",
		]
	)
	var output: Array = []
	var status := OS.execute(OS.get_executable_path(), args, output, true)
	var log := "".join(output)
	var leaked := "MapGen.params, Tuning overrides, LandScore.range_cells, LandScore.enabled"
	if status != 1:
		printerr("FAIL runner_match_state: expected exit 1, got %d\n%s" % [status, log])
		return 1
	for expected in [
		"FAIL test_leak_after_success leaked match state: " + leaked,
		"PASS match defaults after success",
		"FAIL test_leak_after_failure leaked match state: " + leaked,
		"PASS match defaults after failure",
		"Tests failed: 3",
	]:
		if not log.split("\n").has(expected):
			printerr("FAIL runner_match_state: missing %s\n%s" % [expected, log])
			return 1
	print("PASS runner_match_state")
	return 0
