extends "res://tests/helpers/test_helpers.gd"

const PROBE := "res://tests/late_join_probe.gd"
const STARTUP_MS := 35000
const SYNC_MS := 8000


func _test_dedicated_home_capacity_wide() -> int:
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL dedicated home capacity: no free port")
		return 1
	var dir := make_probe_dir("dedicated_home_capacity_%d" % port)
	var args := ["--port=%d" % port, "--report-homes"]
	var probes: Array[Dictionary] = [
		spawn_probe(PROBE, dir.path_join("p0.json"), args + ["--dedicated", "--players=8"]),
	]
	var read := read_probe_at.bind(probes)
	var ok := await wait_until(
		func() -> bool: return read.call(0).get("unclaimed_homes", 0) == 8, STARTUP_MS
	)
	# Each admitted identity stays connected, so the final roster proves all seats are usable.
	for index in range(1, 9):
		if not ok:
			break
		var out := dir.path_join("p%d.json" % index)
		var profile := dir.path_join("player%d.key" % index)
		probes.append(spawn_probe(PROBE, out, args + ["--profile=" + profile]))
		ok = await wait_until(
			func() -> bool:
				var client: Dictionary = read.call(index)
				var id: String = client.get("id", "")
				return (
					id.to_int() > 1
					and client.get("players", {}).has(id)
					and read.call(0).get("players", {}).has(id)
				),
			SYNC_MS
		)
	if ok:
		ok = await wait_until(
			func() -> bool:
				var host: Dictionary = read.call(0)
				var homes: Dictionary = host.get("homes", {})
				var players: Dictionary = host.get("players", {})
				return (
					players.size() == 8
					and homes.size() == 8
					and homes.has_all(players.keys())
					and host.get("castle_owners", {}).size() == 8
					and host.get("unclaimed_homes", -1) == 0
				),
			SYNC_MS
		)
	for index in probes.size():
		if not read.call(index).get("errors", []).is_empty():
			ok = false
	if not ok:
		printerr("FAIL dedicated home capacity: eight identities need eight occupied homes")
		for index in probes.size():
			printerr("dedicated home capacity peer %d: %s" % [index, read.call(index)])
	await stop_probes(probes, 5000)
	_remove_dir(dir)
	if ok:
		print("PASS dedicated home capacity (8 seats)")
	return int(not ok)
