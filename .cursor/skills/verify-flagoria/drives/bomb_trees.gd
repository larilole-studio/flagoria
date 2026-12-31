## launch: --seed 49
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
	var max_range: float = Tuning.value(&"bomb.max_range")
	var blast_radius: float = Tuning.value(&"bomb.blast_radius")
	for y in range(-9, 10):
		for x in range(-9, 10):
			var cell := center + Vector2i(x, y)
			var local := map.map_to_local(cell)
			var point := map.to_global(local)
			var reach := origin.distance_to(point)
			if reach < 48.0 or reach >= distance or not map.has_tree(cell):
				continue
			var landing := BombShot.landing(origin, point - origin, max_range)
			if not BombShot.contains(landing, blast_radius, point):
				continue
			if not Rect2(Vector2(160, 140), Vector2(root.size) - Vector2(320, 280)).has_point(
				to_window(map, local)
			):
				continue
			distance = reach
			target = cell
	if target == center:
		printerr("bomb_trees: no visible tree in throw range")
		done(false)
		return

	step("arm bomb and observe the standing tree")
	await tap_key(KEY_2)
	if not await wait_until(wheel.bomb_armed, 2.0):
		done(false)
		return
	await snapshot("bomb-trees-before")

	step("aim and throw at the tree")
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
	await snapshot("bomb-trees-after")
	done(map.get_cell_source_id(1, target) == -1)
