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
	remove_probe_dir(dir)
	print(
		(
			"device profile restart row: %d ms (%s)"
			% [Time.get_ticks_msec() - started, "PASS" if ok else "FAIL"]
		)
	)
	return 0 if ok else 1


func _run_profile_probe(dir: String, phase: String, args: Array) -> bool:
	var log := dir.path_join(phase + ".log")
	var probe := spawn_isolated_probe(
		PROBE, dir.path_join(phase + ".json"), [phase] + args, dir, log
	)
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
