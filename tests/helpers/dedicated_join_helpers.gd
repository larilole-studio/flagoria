extends "res://tests/helpers/test_helpers.gd"
## Process and readiness helpers for dedicated Join tests.


func start_dedicated_test_host(
	port: int, params_path := "", args: Array[String] = [], engine_args: Array[String] = []
) -> Dictionary:
	var label := "dedicated_%d_%d" % [OS.get_process_id(), port]
	var saved_path := ""
	if params_path.is_empty():
		var params := MapGenParams.make_defaults()
		params.altitude_seed = 2201
		params.moisture_seed = 2202
		params.temperature_seed = 2203
		params.items_seed = 2204
		params.biome_seed = 2205
		var saved := MapSave.save_map(params, label)
		if saved["error"] != "":
			printerr("FAIL dedicated test host save: %s" % saved["error"])
			return {}
		saved_path = saved["path"]
		params_path = saved_path
	var dir := make_probe_dir(label)
	var log_path := dir.path_join("server.log")
	var pid := (
		OS
		. create_process(
			OS.get_executable_path(),
			(
				[
					"--headless",
					"--path",
					ProjectSettings.globalize_path("res://"),
					"--log-file",
					log_path,
				]
				+ engine_args
				+ [
					"--",
					"--server",
					"--port=%d" % port,
					"--params=" + params_path,
				]
				+ args
			)
		)
	)
	return {"pid": pid, "dir": dir, "log": log_path, "saved": saved_path}


func dedicated_test_host_log(host: Dictionary) -> String:
	var path: String = host["log"]
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func wait_for_dedicated_test_host(host: Dictionary, port: int, protocol := "UDP") -> bool:
	var pid: int = host["pid"]
	if pid <= 0:
		return false
	var marker := "Dedicated server listening on %s port %d" % [protocol, port]
	var listening := func() -> bool: return dedicated_test_host_log(host).split("\n").has(marker)
	await wait_until(
		func() -> bool: return not OS.is_process_running(pid) or listening.call(), 30000
	)
	return OS.is_process_running(pid) and listening.call()


func ready_dedicated_test_host(
	port: int,
	scenario: String,
	params_path := "",
	args: Array[String] = [],
	engine_args: Array[String] = []
) -> Dictionary:
	var host := start_dedicated_test_host(port, params_path, args, engine_args)
	if host.is_empty():
		return {}
	if await wait_for_dedicated_test_host(host, port):
		print("%s: dedicated server listening on UDP port %d; starting joins" % [scenario, port])
		return host
	printerr(
		(
			"FAIL %s: server did not listen on UDP port %d before joining\n%s"
			% [scenario, port, dedicated_test_host_log(host)]
		)
	)
	stop_dedicated_test_host(host)
	return {}


func stop_dedicated_test_host(host: Dictionary) -> void:
	var pid: int = host["pid"]
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	_remove_dir(host["dir"])
	if host["saved"] != "":
		DirAccess.remove_absolute(host["saved"])


static func hero_name_tags_agree(read: Callable) -> bool:
	var scout: String = read.call(1)["id"]
	var returning: String = read.call(2)["id"]
	for viewer in [1, 2]:
		var players: Dictionary = read.call(viewer)["players"]
		if (
			players.get(scout, {}).get("tag") != ["Scout", "86ede1"]
			or players.get(returning, {}).get("tag") != ["Returning Player", "ffe392"]
		):
			return false
	return true
