extends "res://tests/helpers/probe_base.gd"
## The host seeks night. In mobs mode it also ticks the ambient band once.

const SEED := 11
var _ticked := false
var _draft_checked := false
var _draft_isolated := false


func _run() -> void:
	var host := has_option("--host")
	var mobs := option("--mode") == "mobs"
	var main = await open_game(host)
	if main == null:
		quit(1)
		return
	if mobs:
		main.get_node("CanvasLayer2/MainMenu").hide()
	if host:
		if mobs:
			root.get_node("GameSettings").set_mob_rate(1.0, false)
		if host_game(main, _params(mobs)) != OK:
			printerr("day_night_probe: could not host")
			quit(1)
			return
		root.get_node("DayNight").seek_phase("night")
		host_listening()
	else:
		await join_game(main)
	var snapshot := _write.bind(main, mobs)
	var budget := WaitBudget.new(60000)
	while game_active(main, budget):
		if (
			host
			and not mobs
			and not _draft_checked
			and FileAccess.file_exists(probe_out + ".apply")
		):
			_check_map_draft(main)
		if mobs and host and not _ticked and _player_alive(main):
			main.get_node("World/Mobs").run_ambient_tick()
			_ticked = true
		if snapshot_due(main):
			snapshot.call()
		await process_frame
	finish(main, snapshot)


func _check_map_draft(main: Node) -> void:
	_draft_checked = true
	var menu := main.get_node("CanvasLayer2/MainMenu")
	if not menu.open_settings_over_match():
		return
	var panel: Control = menu.admin_panel
	panel.find_child("Advanced").button_pressed = true
	panel.find_child("day_night_cycle", true, false).get_node("Check").button_pressed = false
	panel.get_node("Margin/VBox/Buttons/RandomSeed").pressed.emit()
	_draft_isolated = (
		root.get_node("DayNight").enabled and root.get_node("MapGen").params.day_night_cycle
	)
	panel.get_node("Margin/VBox/ButtonsDefaults/Back").pressed.emit()


func _params(mobs: bool) -> MapGenParams:
	var params := MapGenParams.make_defaults()
	var offset := 0 if mobs else 1
	if mobs:
		params.biome_frequency = 0.0
	params.altitude_seed = SEED
	params.moisture_seed = SEED + offset
	params.temperature_seed = SEED + 2 * offset
	params.items_seed = SEED + 3 * offset
	params.biome_seed = SEED + 4 * offset
	return params


func _player_alive(main) -> bool:
	for child in main.get_node("World").get_children():
		if child is CharacterBody2D and Mob.is_alive(child):
			return true
	return false


func _rows(main) -> Array:
	var rows: Array = []
	var mobs_node: Node = main.get_node_or_null("World/Mobs")
	if mobs_node == null:
		return rows
	for child in mobs_node.get_children():
		if child is Mob and not child.is_queued_for_deletion():
			(
				rows
				. append(
					{
						"name": str(child.name),
						"type": str(child.mob_type),
						"x": int(round(child.home.x)),
						"y": int(round(child.home.y)),
					}
				)
			)
	rows.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return str(a["name"]) < str(b["name"])
	)
	return rows


func _write(main, mobs: bool) -> void:
	var clock := root.get_node("DayNight")
	var data: Dictionary
	if mobs:
		data = {
			"ready": _player_alive(main),
			"phase": clock.phase(),
			"scale": clock.spawn_scale(),
			"ticked": _ticked,
			"rows": _rows(main),
		}
	else:
		data = clock.report()
		data["draft_checked"] = _draft_checked
		data["draft_isolated"] = _draft_isolated
	data["errors"] = _errors.snapshot()
	write_result(data)
