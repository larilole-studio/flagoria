extends "res://tests/helpers/dedicated_join_helpers.gd"

const PROBE := "res://tests/device_profile_probe.gd"
const LEGACY_MAP := "res://tests/fixtures/world_save_v1.json"


func _test_device_profile_restart() -> int:
	var started := Time.get_ticks_msec()
	var dir := make_probe_dir("device_profile_%d" % OS.get_process_id())
	var port_socket := UDPServer.new()
	var ok := port_socket.listen(0, "127.0.0.1") == OK
	if ok:
		var port := port_socket.get_local_port()
		port_socket.stop()
		ok = await _run_profile_probe(dir, "write", [])
		if ok:
			var host := await ready_dedicated_test_host(port, "device profile", LEGACY_MAP)
			ok = not host.is_empty()
			if ok:
				ok = await _run_profile_probe(dir, "read", [str(port)])
				stop_dedicated_test_host(host)
	else:
		printerr("FAIL device profile: could not reserve a UDP port")
	_remove_profile_scratch(dir)
	print(
		(
			"device profile restart row: %d ms (%s)"
			% [Time.get_ticks_msec() - started, "PASS" if ok else "FAIL"]
		)
	)
	return 0 if ok else 1


func _run_profile_probe(dir: String, phase: String, args: Array) -> bool:
	var previous := {}
	for key in ["XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"]:
		previous[key] = OS.get_environment(key) if OS.has_environment(key) else null
		var path := dir.path_join(key)
		DirAccess.make_dir_recursive_absolute(path)
		OS.set_environment(key, path)
	var log := dir.path_join(phase + ".log")
	var probe := spawn_probe(PROBE, dir.path_join(phase + ".json"), [phase] + args, false, log)
	for key in previous:
		if previous[key] == null:
			OS.unset_environment(key)
		else:
			OS.set_environment(key, previous[key])
	var pid: int = probe["pid"]
	if pid > 0:
		var exited := await wait_until(func() -> bool: return not OS.is_process_running(pid), 30000)
		if not exited:
			OS.kill(pid)
		elif (
			OS.get_process_exit_code(pid) == 0
			and "SCRIPT ERROR:" not in FileAccess.get_file_as_string(log)
		):
			return true
	printerr("FAIL device profile %s process:\n%s" % [phase, FileAccess.get_file_as_string(log)])
	return false


func _remove_profile_scratch(path: String) -> void:
	for child in DirAccess.get_directories_at(path):
		_remove_profile_scratch(path.path_join(child))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
