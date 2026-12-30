extends "res://tests/helpers/test_helpers.gd"

const Batch := preload("res://tests/net/test_regrow_batch.gd")


class SnapshotApi:
	extends Batch.FakeApi

	func _get_peer_ids() -> PackedInt32Array:
		return PackedInt32Array([2, 3])


func _test_server_snapshot_budget() -> int:
	print("-- test_server_snapshot_budget")
	var snapshots := ServerSnapshots.new()
	var api := SnapshotApi.new()
	var now := [0]
	var sent: Array[int] = []
	var send := func(peer_id: int) -> void: sent.append(peer_id)
	snapshots.clock = func() -> int: return now[0]
	snapshots.enqueue(2, api)
	snapshots.enqueue(3, api)
	snapshots.service(api, send)
	now[0] = 249
	snapshots.service(api, send)
	if sent != [2]:
		printerr("FAIL server snapshot budget: sent %s before interval" % [sent])
		return 1
	now[0] = 250
	snapshots.service(api, send)
	if sent != [2, 3]:
		printerr("FAIL server snapshot budget: next join did not receive its snapshot")
		return 1
	return 0


func _test_server_request_budgets() -> int:
	print("-- test_server_request_budgets")
	var peer := ServerRequestBudget.new()
	var other_peer := ServerRequestBudget.new()
	var fail := 0
	for limits in [
		[ServerRequestBudget.Action.BUILD, 8, 250_000],
		[ServerRequestBudget.Action.UPGRADE, 16, 250_000],
		[ServerRequestBudget.Action.GATE, 4, 500_000],
		[ServerRequestBudget.Action.ORDER, 8, 250_000],
		[ServerRequestBudget.Action.TRADE, 4, 500_000],
		[ServerRequestBudget.Action.BOMB, 4, 250_000],
		[ServerRequestBudget.Action.REPLY, 4, 250_000],
	]:
		var action: ServerRequestBudget.Action = limits[0]
		for _request in limits[1]:
			if not peer.allow(action, 0):
				printerr("FAIL server request budget refused burst for %d" % action)
				fail += 1
		if (
			peer.allow(action, limits[2] - 1)
			or not other_peer.allow(action, 0)
			or not peer.allow(action, limits[2])
			or peer.allow(action, limits[2])
		):
			printerr("FAIL server request budget did not isolate peers or refill %d" % action)
			fail += 1
	return fail


func _test_server_request_shapes() -> int:
	print("-- test_server_request_shapes")
	var fail := 0
	for spec in [
		[BuildCosts.PLANK, 10, true],
		[BuildCosts.PLANK, 11, false],
		[BuildCosts.WALL_BLOCK, 256, true],
		[BuildCosts.WALL_BLOCK, 257, false],
		[BuildCosts.WALL_UPGRADE, 2, false],
		[BuildCosts.TOWER, 1, true],
		[BuildCosts.TOWER, 2, false],
		[&"unknown", 1, false],
	]:
		if ConstructionPlacer.request_cells_fit(spec[0], spec[1]) != spec[2]:
			printerr("FAIL server build request shape %s" % [spec])
			fail += 1
	var names := PackedStringArray(["soldier_1"])
	if not SoldierFormations.order_names_fit(names):
		printerr("FAIL server order request refused a normal unit name")
		fail += 1
	if SoldierFormations.order_names_fit(PackedStringArray(["a".repeat(65)])):
		printerr("FAIL server order request accepted an oversized unit name")
		fail += 1
	names.resize(1025)
	if SoldierFormations.order_names_fit(names):
		printerr("FAIL server order request accepted too many units")
		fail += 1
	return fail


func _test_server_movement_acceptance() -> int:
	print("-- test_server_movement_acceptance")
	var movement := RemoteMovement.new()
	var path := func(at: Vector2) -> bool: return not (at.x > 10.0 and at.x < 14.0)
	movement.reset(0, 100.0)
	var fail := 0
	for sample in [
		[Vector2.ZERO, Vector2(8, 0), 0, true, "ordinary step"],
		[Vector2(8, 0), Vector2(22, 0), 0, false, "crosses an obstacle"],
		[Vector2(8, 0), Vector2(8, 20), 0, false, "exceeds remaining distance"],
		[Vector2(8, 0), Vector2(8, 100), 10_000_000, false, "exceeds idle cap"],
		[Vector2(8, 0), Vector2(INF, 0), 10_000_000, false, "nonfinite coordinates"],
		[Vector2(8, 0), Vector2(8, 20), 10_000_000, true, "replenished distance"],
	]:
		if movement.accepts(sample[0], sample[1], sample[2], 100.0, path) != sample[3]:
			printerr("FAIL server movement acceptance: %s" % sample[4])
			fail += 1
	return fail
