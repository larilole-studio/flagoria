extends "res://tests/helpers/test_helpers.gd"

const PROBE := "res://tests/early_ruins_probe.gd"


func _test_early_ruins_claim_sync() -> int:
	return await _claim_round(false)


func _test_citadel_claim_late_join() -> int:
	return await _claim_round(true)


func _test_castle_foundation_finish_sync() -> int:
	return await _claim_round(false, true)


func _claim_round(citadel: bool, foundation := false) -> int:
	## Wait for explicit ownership on each peer and, for citadels, the late joiner.
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL early ruins claim sync: no free port")
		return 1
	var dir := make_probe_dir("early_ruins_claim_sync_%d_%d" % [OS.get_process_id(), port])
	var args := ["--port=%d" % port]
	if citadel:
		args.append("--citadel")
	if foundation:
		args.append("--foundation")
	var probes: Array[Dictionary] = [
		spawn_probe(PROBE, dir.path_join("p0.json"), args + ["--host"])
	]
	var ready := await wait_until(
		func() -> bool: return not read_probe_at(0, probes).is_empty(), 12000
	)
	var host := read_probe_at(0, probes)
	var client: Dictionary = {}
	var late: Dictionary = {}
	if ready and host.get("ready", false):
		probes.append(spawn_probe(PROBE, dir.path_join("client.json"), args))
		client = await wait_result(probes[1], 26000)
		var claimant := int(client.get("peer", 0))
		if claimant > 1:
			await wait_until(
				func() -> bool:
					return (
						read_probe_at(0, probes).get("owner") == claimant
						and (not foundation or read_probe_at(0, probes).get("name") == "castle")
					),
				3000
			)
		host = read_probe_at(0, probes)
		if (citadel or foundation) and claimant > 1:
			var observer := args + ["--observe=%d" % claimant]
			probes.append(spawn_probe(PROBE, dir.path_join("late.json"), observer))
			late = await wait_result(probes[2], 18000)
	await stop_probes(probes, 5000)
	_remove_dir(dir)
	var peer := int(client.get("peer", 0))
	if (
		peer <= 1
		or not client.get("saw_neutral", false)
		or host.get("owner") != peer
		or client.get("owner") != peer
		or host.get("marker_owner") != peer
		or client.get("marker_owner") != peer
		or not host.get("errors", []).is_empty()
		or not client.get("errors", []).is_empty()
	):
		printerr("FAIL early ruins claim sync: host %s, client %s" % [host, client])
		return 1
	if foundation and not _matches_finish(host, client, late):
		printerr("FAIL foundation finish sync: host %s, client %s, late %s" % [host, client, late])
		return 1
	if citadel:
		var group_differs := false
		for state: Dictionary in [host, client, late]:
			group_differs = group_differs or not _matches_group(state, peer)
		if (
			not host.get("contested", false)
			or not host.get("garrison_blocked", false)
			or not client.get("saw_garrison", false)
			or late.get("owner") != peer
			or late.get("marker_owner") != peer
			or not late.get("errors", []).is_empty()
			or group_differs
		):
			printerr("FAIL citadel claim sync: host %s, client %s, late %s" % [host, client, late])
			return 1
	return 0


func _matches_group(state: Dictionary, peer: int) -> bool:
	var group: Array = state.get("group", [])
	return (
		group.size() == 4
		and int(group[0]) == peer
		and int(group[1]) == peer
		and int(group[2]) == 27
		and group[3] == true
		and not state.get("pending", true)
		and not state.get("occupied", true)
		and state.get("defenders", -1) == 0
	)


func _matches_finish(host: Dictionary, client: Dictionary, late: Dictionary) -> bool:
	if (
		host.get("charged") != [40.0, 30.0]
		or client.get("balance") != [40.0, 30.0]
		or not late.get("errors", []).is_empty()
	):
		return false
	for state in [host, client, late]:
		if (
			state.get("name") != "castle"
			or state.get("owner") != client.get("peer")
			or state.get("marker_owner") != client.get("peer")
			or state.get("id", 0) == 0
			or state.get("id") != host.get("id")
			or state.get("rotation") != host.get("rotation")
			or state.get("start_castle", true)
		):
			return false
	return true
