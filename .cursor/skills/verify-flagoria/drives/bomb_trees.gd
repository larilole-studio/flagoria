## launch: --seed 42
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const WorldMap := preload("res://Scripts/world/TileMap.gd")


func run() -> void:
	if not await start_game():
		return
	var map := current_scene.get_node(WORLD_MAP) as WorldMap
	var bombs := current_scene.get_node("World/BombThrows") as BombThrows
	var wheel := current_scene.get_node("CanvasLayer1/ToolWheel") as ToolWheel
	var origin := hero().to_global(AttackAim.ORIGIN)
	var center := map.local_to_map(map.to_local(origin))
	var target := center
	var distance := INF
	var bush := InteractableCatalog.by_id("bush")
	for y in range(-9, 10):
		for x in range(-9, 10):
			var cell := center + Vector2i(x, y)
			var local := map.map_to_local(cell)
			var reach := origin.distance_to(map.to_global(local))
			if reach < 48.0 or reach > 150.0 or reach >= distance or map.choppable(cell) != bush:
				continue
			if not Rect2(Vector2(160, 140), Vector2(root.size) - Vector2(320, 280)).has_point(
				to_window(map, local)
			):
				continue
			distance = reach
			target = cell
	if target == center:
		printerr("bomb_trees: no visible bush in throw range")
		done(false)
		return

	step("arm bomb and observe the standing bush")
	await tap_key(KEY_2)
	if not await wait_until(wheel.bomb_armed, 2.0):
		done(false)
		return
	await snapshot("bomb-bush-before")

	step("aim and throw at the bush")
	var at := to_window(map, map.map_to_local(target))
	for pressed in [true, false]:
		var button := InputEventMouseButton.new()
		button.position = at
		button.global_position = at
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		Input.parse_input_event(button)
		await process_frame
	if not await wait_until(func() -> bool: return bombs.has_phase(BombThrows.Phase.BLAST), 3.0):
		done(false)
		return
	if not await wait_until(
		func() -> bool: return not bombs.has_phase(BombThrows.Phase.BLAST), 2.0
	):
		done(false)
		return
	step("observe the cleared blast area")
	await snapshot("bomb-bush-after")
	done(map.choppable(target) == null)
