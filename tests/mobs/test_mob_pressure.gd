extends "res://tests/helpers/test_helpers.gd"


func _test_mob_pressure() -> int:
	print("-- test_mob_pressure")
	for row in [
		[0.0, 2, 112.0, 3, 0.30, 2],
		[300.0, 2, 88.0, 2, 0.165, 2],
		[600.0, 1, 64.0, 1, 0.03, 1],
		[1200.0, 1, 64.0, 1, 0.03, 1],
	]:
		var pressure := MobPressure.at(row[0])
		if (
			pressure.damage != row[1]
			or pressure.chase_radius != row[2]
			or pressure.pack_size != row[3]
			or not is_equal_approx(pressure.tough_share, row[4])
			or pressure.routine_hp != row[5]
		):
			printerr("FAIL mob_pressure at %s seconds" % row[0])
			return 1

	var scene := mount_seeded_tree_world(11, 0.0)
	var world := scene.get_node("World/worldMap") as TileMap
	var players := [Vector2i(-11, -17)]
	var early: Array = (
		MobSpawner.plan_tick(world, players, [], 11, 0, 2.0, 1.0, MobPressure.at(0))["spawn"]
	)
	var late: Array = (
		MobSpawner.plan_tick(world, players, [], 11, 0, 2.0, 1.0, MobPressure.at(600))["spawn"]
	)
	scene.queue_free()
	if early.size() <= late.size() or late.size() != 6:
		printerr(
			"FAIL mob_pressure: early pack count %s, late count %s" % [early.size(), late.size()]
		)
		return 1

	var saved := WorldSave.new()
	saved.clock_from_variant({"elapsed": 20.0, "match_seconds": 1220.0})
	var reloaded := WorldSave.new()
	reloaded.clock_from_variant(saved.clock_to_dict())
	var passed := reloaded.match_seconds == 1220.0 and reloaded.clock_elapsed == 20.0
	reloaded.clock_from_variant({"elapsed": 120.0})
	passed = passed and reloaded.match_seconds == 120.0
	var params := MapGenParams.new()
	params.day_night_cycle = false
	DayNight.begin(params, 20.0, saved.match_seconds)
	await process_frame
	await process_frame
	passed = passed and DayNight.match_seconds > 1220.0 and DayNight.elapsed == 20.0
	DayNight.seek_phase("day")
	passed = passed and DayNight.match_seconds > 1220.0
	DayNight.stop()
	if not passed:
		printerr("FAIL mob_pressure: match age across save, cycle-off play or phase seek")
	return 0 if passed else 1
