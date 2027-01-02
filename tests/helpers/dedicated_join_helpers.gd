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


func spawn_isolated_probe(
	script: String, out: String, args: Array, dir: String, log_path := ""
) -> Dictionary:
	var previous := {}
	for key in ["XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"]:
		previous[key] = OS.get_environment(key) if OS.has_environment(key) else null
		var path := dir.path_join(key)
		DirAccess.make_dir_recursive_absolute(path)
		OS.set_environment(key, path)
	var probe := spawn_probe(script, out, args, false, log_path)
	for key in previous:
		if previous[key] == null:
			OS.unset_environment(key)
		else:
			OS.set_environment(key, previous[key])
	return probe


func remove_probe_dir(dir: String) -> void:
	for child in DirAccess.get_directories_at(dir):
		remove_probe_dir(dir.path_join(child))
	_remove_dir(dir)
