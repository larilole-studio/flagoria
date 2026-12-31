extends "res://tests/helpers/test_helpers.gd"


func _test_dedicated_manual_rejoin() -> int:
	print("-- test_dedicated_manual_rejoin")
	var dir := make_probe_dir("manual_rejoin_%d" % OS.get_process_id())
	var probe := spawn_probe(
		"res://tests/dedicated_rejoin_menu_probe.gd", dir.path_join("result.json"), []
	)
	var result := await wait_result(probe, 75000)
	await stop_probes([probe], 1000)
	if result.get("ok", false):
		return 0
	printerr("FAIL dedicated manual Rejoin scenario")
	return 1
