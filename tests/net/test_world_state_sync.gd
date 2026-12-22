extends "res://tests/helpers/test_helpers.gd"
## Seeded peers converge on the night clock and ambient mob state.

const NIGHT_PROBE := "res://tests/day_night_probe.gd"
const ROWS := {
	"test_day_night_sync": {"probe": NIGHT_PROBE, "mode": "clock", "joiners": 2},
	"test_night_mob_sync": {"probe": NIGHT_PROBE, "mode": "mobs", "joiners": 1},
}
const TIMEOUT_MS := 20000


func _test_day_night_sync() -> int:
	return await _run_world_state_row("test_day_night_sync")


func _test_night_mob_sync() -> int:
	return await _run_world_state_row("test_night_mob_sync")


func _run_world_state_row(test_name: String) -> int:
	print("-- " + test_name)
	var row: Dictionary = ROWS[test_name]
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL %s: no free UDP port" % test_name)
		return 1
	var label := "%s_%d_%d" % [test_name, OS.get_process_id(), port]
	var dir := make_probe_dir(label)
	var mode: String = row["mode"]
	var args := ["--port=%d" % port, "--mode=" + mode]
	var probes: Array[Dictionary] = [
		spawn_probe(row["probe"], dir.path_join("host.json"), args + ["--host"])
	]
	var read := read_probe_at.bind(probes)
	var host_pid: int = probes[0]["pid"]
	await wait_until(
		func() -> bool:
			var host: Dictionary = read.call(0)
			return (
				_host_ready(host, mode)
				or (host.is_empty() and (host_pid <= 0 or not OS.is_process_running(host_pid)))
			),
		TIMEOUT_MS
	)
	var passed := _host_ready(read.call(0), mode)
	if passed:
		for i in range(1, row["joiners"] + 1):
			if mode == "clock" and i == 2:
				if not await _apply_clock_setting(probes[0]["out"], read):
					passed = false
					break
			probes.append(spawn_probe(row["probe"], dir.path_join("peer%d.json" % i), args))
			if not await wait_until(
				func() -> bool:
					var host: Dictionary = read.call(0)
					for peer in range(1, i + 1):
						if not _matches(read.call(peer), host, mode):
							return false
					return true,
				TIMEOUT_MS
			):
				printerr("FAIL %s: peer %d %s host %s" % [test_name, i, read.call(i), read.call(0)])
				passed = false
				break
	else:
		printerr("FAIL %s: host %s" % [test_name, read.call(0)])
	await stop_probes(probes, 10000)
	for i in probes.size():
		var data: Dictionary = read.call(i)
		if not data.get("errors", []).is_empty():
			printerr("FAIL %s: peer %d errors %s" % [test_name, i, data["errors"]])
			passed = false
	var host: Dictionary = read.call(0)
	_remove_dir(dir)
	if passed:
		var suffix := " (%d rows)" % host.get("rows", []).size() if mode == "mobs" else ""
		print("PASS " + test_name + suffix)
	return int(not passed)


func _apply_clock_setting(host_output: String, read: Callable) -> bool:
	var applied := (
		publish_probe_command(host_output + ".apply", "off")
		and await wait_until(
			func() -> bool: return read.call(0).get("draft_checked", false), TIMEOUT_MS
		)
	)
	var host: Dictionary = read.call(0)
	if not applied or not host.get("draft_isolated", false) or host.get("enabled", true):
		printerr(
			"FAIL day_night_sync: draft affected the running clock or apply did not turn it off"
		)
		return false
	return true


func _host_ready(data: Dictionary, mode: String) -> bool:
	match mode:
		"clock":
			return _night(data)
		"mobs":
			return bool(data.get("ticked", false))
	return false


func _matches(data: Dictionary, host: Dictionary, mode: String) -> bool:
	match mode:
		"clock":
			return _clock_matches(data, host)
		"mobs":
			return _mobs_match(data, host)
	return false


func _night(data: Dictionary) -> bool:
	return (
		bool(data.get("synced", false))
		and str(data.get("phase", "")) == "night"
		and bool(data.get("enabled", false))
	)


func _clock_matches(data: Dictionary, host: Dictionary) -> bool:
	if not host.get("enabled", true):
		return (
			data.get("synced", false)
			and not data.get("enabled", true)
			and data.get("phase", "") == "day"
			and is_equal_approx(float(data.get("elapsed", -1.0)), float(host.get("elapsed", -2.0)))
		)
	if not _night(data) or not _night(host):
		return false
	var gap := absf(float(data.get("elapsed", -1.0)) - float(host.get("elapsed", -2.0)))
	gap = minf(gap, DayNight.CYCLE_SECONDS - gap)
	if gap > 2.0:
		return false
	var mine: Array = data.get("tint", [])
	var theirs: Array = host.get("tint", [])
	if mine.size() != 3 or theirs.size() != 3:
		return false
	for i in 3:
		if absf(float(mine[i]) - float(theirs[i])) > 0.02:
			return false
	return true


func _mobs_match(client: Dictionary, host: Dictionary) -> bool:
	if str(host.get("phase", "")) != "night" or str(client.get("phase", "")) != "night":
		return false
	if not bool(host.get("ticked", false)):
		return false
	if not is_equal_approx(float(host.get("scale", 0.0)), 2.0):
		return false
	if not is_equal_approx(float(client.get("scale", -1.0)), float(host.get("scale", 0.0))):
		return false
	var rows: Array = host.get("rows", [])
	return not rows.is_empty() and rows == client.get("rows", [])
