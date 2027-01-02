extends "res://tests/helpers/test_helpers.gd"

const PROBE := "res://tests/dedicated_harvest_probe.gd"
const FIRST_ONLY := {"first": true, "second": false, "far": false, "rock": false}
const FIRST_AND_ROCK := {"first": true, "second": false, "far": false, "rock": true}


func _test_dedicated_websocket_harvest() -> int:
	print("-- test_dedicated_websocket_harvest")
	var listener := TCPServer.new()
	if listener.listen(0, "127.0.0.1") != OK:
		return 1
	var port := listener.get_local_port()
	listener.stop()
	var dir := make_probe_dir("websocket_harvest_%d" % port)
	var probes: Array[Dictionary] = []
	for role in ["server", "actor"]:
		probes.append(
			spawn_probe(
				PROBE, dir.path_join(role + ".json"), ["--port=%d" % port, "--role=" + role]
			)
		)
	var read := read_probe_at.bind(probes)
	var ok := await wait_until(
		func() -> bool:
			var id := str(int(read.call(1).get("id", 0)))
			return read.call(0).get("peers", {}).has(id),
		15000
	)
	if ok:
		probes.append(
			spawn_probe(
				PROBE, dir.path_join("observer.json"), ["--port=%d" % port, "--role=observer"]
			)
		)
	ok = (
		ok
		and await wait_until(
			func() -> bool:
				var actor: Dictionary = read.call(1)
				var id := str(int(actor.get("id", 0)))
				return (
					not actor.get("targets", {}).is_empty()
					and read.call(0).get("peers", {}).has(id)
					and read.call(2).get("peers", {}).has(id)
					and read.call(0).get("peers", {}).size() == 2
				),
			30000
		)
	)
	if ok:
		ok = await _harvest_round(read, probes[1]["out"] + ".harvest")
	for index in probes.size():
		var state: Dictionary = read.call(index)
		ok = ok and state.get("errors", []).is_empty()
		if not ok:
			printerr("Dedicated harvest peer %d: %s" % [index, state])
	await stop_probes(probes, 5000)
	_remove_dir(dir)
	return int(not ok)


func _harvest_round(read: Callable, command: String) -> bool:
	if (
		not publish_probe_command(command, "batch")
		or not await wait_until(
			func() -> bool:
				return (
					read.call(1).get("completed", "") == "batch"
					and read.call(0).get("harvested", {}).get("first", false)
					and read.call(1).get("harvested", {}).get("first", false)
					and read.call(2).get("harvested", {}).get("first", false)
					and not read.call(2).get("swinging", false)
				),
			8000
		)
	):
		printerr("FAIL dedicated WebSocket harvest: first chop never finished on the observer")
		return false
	for index in 3:
		if read.call(index).get("harvested", {}) != FIRST_ONLY:
			printerr(
				"FAIL dedicated WebSocket harvest: simultaneous or distant harvest was applied"
			)
			return false
	if not read.call(2).get("pose_before_cut", false):
		printerr("FAIL dedicated WebSocket harvest: observer missed the chop before the plant fell")
		return false
	if (
		not publish_probe_command(command, "rock")
		or not await wait_until(func() -> bool: return read.call(1).get("stone", 0) == 1, 8000)
	):
		printerr("FAIL dedicated WebSocket harvest: the follow-up mining action did not finish")
		return false
	if not await wait_until(
		func() -> bool:
			return (
				read.call(0).get("harvested", {}) == FIRST_AND_ROCK
				and read.call(1).get("harvested", {}) == FIRST_AND_ROCK
				and read.call(2).get("harvested", {}) == FIRST_AND_ROCK
			),
		5000
	):
		printerr("FAIL dedicated WebSocket harvest: rock depletion differed across the session")
		return false
	print("PASS dedicated WebSocket harvest: one in-reach action and shared node state")
	return true
