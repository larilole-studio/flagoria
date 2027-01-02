extends "res://tests/helpers/test_helpers.gd"
## Server port and map params from command-line args.


func _test_server_port_from_args() -> int:
	## `-- --server [--port N]` picks the dedicated-server port; 0 means GUI launch.
	print("-- test_server_port_from_args")
	var main_script = load("res://flagoria_main.gd")
	var cases := [
		[[], 0],
		[["--port", "9799"], 0],
		[["--server"], 9786],
		[["--server", "--port", "9799"], 9799],
		[["--server", "--port=9799"], 9799],
		[["--server", "--port", "abc"], -1],
		[["--server", "--port"], -1],
		[["--server", "--port=0"], -1],
		[["--server", "--port", "65536"], -1],
	]
	var fail := 0
	for case in cases:
		var got: int = main_script.server_port_from_args(PackedStringArray(case[0]))
		if got != case[1]:
			printerr("FAIL server_port_from_args %s = %s, want %s" % [case[0], got, case[1]])
			fail += 1
	if fail == 0:
		print("PASS test_server_port_from_args (%s cases)" % cases.size())
	return fail


func _test_server_params_from_args() -> int:
	print("-- test_server_params_from_args")
	var main_script = load("res://flagoria_main.gd")
	var params := MapGenParams.make_defaults()
	params.altitude_seed = 1101
	params.moisture_seed = 1102
	params.temperature_seed = 1103
	params.items_seed = 1104
	params.biome_seed = 1105
	params.water_max_alt = 0.125
	var saved := MapSave.save_map(params, "test_server_params")
	var path: String = saved["path"]
	var fail := 0
	for case in [
		[["--server"], "", 8],
		[["--server", "--players=2"], "", 2],
		[["--server", "--players=9"], "--players must be"],
		[["--server", "--params", path], ""],
		[["--server", "--params=" + ProjectSettings.globalize_path(path)], ""],
		[["--server", "--params"], "needs a map save"],
		[["--server", "--params", "--port=9799"], "needs a map save"],
		[["--server", "--params="], "needs a map save"],
		[["--server", "--params", "user://no_such_save.json"], "no map save"],
	]:
		var got: Dictionary = main_script.server_params_from_args(PackedStringArray(case[0]))
		var has_file: bool = case.size() == 2 and case[1] == ""
		var ok: bool = got["error"] == "" if case[1] == "" else case[1] in got["error"]
		if ok and has_file:
			ok = got["params"] != null and got["params"].to_dict() == params.to_dict()
		elif ok and case[1] == "":
			ok = got["params"] != null and got["params"].starting_players == case[2]
		elif ok:
			ok = got["params"] == null
		if not ok:
			printerr("FAIL server_params_from_args %s = %s" % [case[0], got])
			fail += 1
	DirAccess.remove_absolute(path)
	if fail == 0:
		print("PASS test_server_params_from_args")
	return fail


func _test_params_mount_copy() -> int:
	## Exercise the same one-shot CLI as the container, using byte-copied saves.
	print("-- test_params_mount_copy")
	var params := MapGenParams.make_defaults()
	params.altitude_seed = 43701
	params.starting_players = 8
	params.ensure_seeds()
	var saved := MapSave.save_map(params, "test_params_mount")
	if saved["error"] != "":
		printerr("FAIL params_mount_copy save: %s" % saved["error"])
		return 1
	var root := ProjectSettings.globalize_path("res://")
	var cli := PackedStringArray(["--headless", "--path", root, "--quit-after", "5", "--"])
	var fail := 0
	var over_capacity := '{"format_version":1,"params":{"starting_players":9}}'
	for case in [
		[saved["path"], 0, "Dedicated params OK: seed 43701, starting players 8"],
		[
			"res://tests/fixtures/world_save_v1.json",
			0,
			"Dedicated params OK: seed 4242, starting players 1"
		],
		[
			"res://tests/fixtures/world_save_v2.json",
			0,
			"Dedicated params OK: seed 4242, starting players 1"
		],
		["", 1, "Dedicated params preflight failed: starting_players must be from 1 to 8"],
	]:
		var bytes := (
			over_capacity.to_utf8_buffer()
			if case[0] == ""
			else FileAccess.get_file_as_bytes(case[0])
		)
		var mounted := _write_temp_bytes(bytes)
		var output: Array = []
		var args := cli + PackedStringArray(["--check-params=" + mounted])
		var exit_code := OS.execute(OS.get_executable_path(), args, output, true)
		DirAccess.remove_absolute(mounted)
		if exit_code != case[1] or output.is_empty() or not case[2] in output[0]:
			printerr("FAIL params_mount_copy exit %s, want %s: %s" % [exit_code, case[2], output])
			fail += 1
	DirAccess.remove_absolute(saved["path"])
	if fail == 0:
		print("PASS test_params_mount_copy")
	return fail


var _params_copy_n := 0


func _write_temp_bytes(bytes: PackedByteArray) -> String:
	## An absolute path outside user://, the shape of a mounted params file.
	_params_copy_n += 1
	var path := OS.get_temp_dir().path_join(
		"flagoria_params_%d_%d.json" % [OS.get_process_id(), _params_copy_n]
	)
	var handle := FileAccess.open(path, FileAccess.WRITE)
	handle.store_buffer(bytes)
	handle.close()
	return path
