extends "res://tests/helpers/test_helpers.gd"

const PROBE := "res://tests/early_ruins_probe.gd"


func _test_early_ruins_claim_sync() -> int:
	## The joiner gets a neutral castle first. Both peers then see exactly the joiner's owner id.
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL early ruins claim sync: no free port")
		return 1
	var dir := make_probe_dir("early_ruins_claim_sync_%d_%d" % [OS.get_process_id(), port])
	var args := ["--port=%d" % port]
	var probes: Array[Dictionary] = [
		spawn_probe(PROBE, dir.path_join("p0.json"), args + ["--host"])
	]
	var ready := await wait_until(
		func() -> bool: return not read_probe_at(0, probes).is_empty(), 12000
	)
	var host := read_probe_at(0, probes)
	var client: Dictionary = {}
	if ready and host.get("ready", false):
		probes.append(spawn_probe(PROBE, dir.path_join("client.json"), args))
		client = await wait_result(probes[1], 23000)
		var claimant := int(client.get("peer", 0))
		if claimant > 1:
			await wait_until(
				func() -> bool: return read_probe_at(0, probes).get("owner") == claimant, 3000
			)
		host = read_probe_at(0, probes)
	await stop_probes(probes, 5000)
	_remove_dir(dir)
	var peer := int(client.get("peer", 0))
	if (
		peer <= 1
		or not client.get("saw_neutral", false)
		or host.get("owner") != peer
		or client.get("owner") != peer
		or not host.get("errors", []).is_empty()
		or not client.get("errors", []).is_empty()
	):
		printerr("FAIL early ruins claim sync: host %s, client %s" % [host, client])
		return 1
	return 0
