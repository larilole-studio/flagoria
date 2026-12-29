extends "res://tests/helpers/test_helpers.gd"


func _test_mob_pressure() -> int:
	print("-- test_mob_pressure")
	for age in [0.0, 300.0, 600.0, 1200.0]:
		var pressure := MobPressure.at(age)
		if (
			pressure.damage != 2
			or pressure.chase_radius != 112.0
			or pressure.pack_size != 3
			or not is_equal_approx(pressure.tough_share, 0.30)
			or pressure.routine_hp != 2
		):
			printerr("FAIL mob_pressure at %s seconds" % age)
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
