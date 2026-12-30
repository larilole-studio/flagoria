extends "res://tests/helpers/test_helpers.gd"


func _test_castle_travel_save() -> int:
	var state := CastleTravelState.new()
	var gate := Vector2i(12, -9)
	state.observe(gate, 1, false, 0.0)
	var ok := state.refusal(gate, 1, 1200.0) == "Visit the destination on foot"
	state.visit(gate, 1)
	ok = ok and state.refusal(gate, 1, 599.0) == "Hold the destination uncontested for one full day"
	ok = ok and state.refusal(gate, 1, 600.0).is_empty()
	state.observe(gate, 1, true, 601.0)
	state.observe(gate, 1, false, 700.0)
	ok = ok and not state.refusal(gate, 1, 1299.0).is_empty()
	state.start_cooldown(1, 1300.0)
	var save := WorldSave.new()
	save.castle_travel = state.save_state(1320.0)
	var loaded := WorldSave.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(save.world_to_dict()))
	ok = ok and loaded.world_from_dict(data).is_empty()
	var restored := CastleTravelState.new()
	restored.restore_state(loaded.castle_travel)
	ok = ok and restored.refusal(gate, 1, 1320.0).is_empty()
	ok = ok and restored.cooldown(1, 1320.0) == 280.0
	ok = ok and restored.cooldown(1, 1600.0) == 0.0
	restored.observe(gate, 2, false, 1600.0)
	ok = ok and restored.refusal(gate, 2, 2200.0) == "Visit the destination on foot"
	if not ok:
		printerr("FAIL castle travel save: visit, clock, contest or cooldown")
	return 0 if ok else 1
