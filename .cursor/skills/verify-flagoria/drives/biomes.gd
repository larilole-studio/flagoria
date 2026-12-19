extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42


func run() -> void:
	if not await start_game():
		return
	var world: TileMap = current_scene.get_node(WORLD_MAP)
	var camera: Camera2D = hero().get_node("Camera2D")
	var overlay: Label = current_scene.get_node("CanvasLayer1/BiomeOverlay")
	var start := world.local_to_map(world.to_local(hero().global_position))
	step("survey the home island from spawn")
	await tap_key(KEY_F3)
	await snapshot("home-island")

	var directions := {
		Vector2i.RIGHT: "ui_right",
		Vector2i.DOWN: "ui_down",
		Vector2i.LEFT: "ui_left",
		Vector2i.UP: "ui_up"
	}
	step("walk across the island and zoom out")
	for direction: Vector2i in directions:
		if world.predicted_clear(start + direction):
			await hold(directions[direction], 30)
			break
	var original_zoom := camera.zoom.x
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.position = Vector2(root.size) / 2.0
	wheel.pressed = true
	Input.parse_input_event(wheel)
	var zoomed := await wait_until(
		func() -> bool:
			return (
				camera.zoom.x < original_zoom
				and is_equal_approx(camera.get_canvas_transform().get_scale().x, camera.zoom.x)
			),
		2.0
	)
	var end := world.local_to_map(world.to_local(hero().global_position))
	await snapshot("island-terrain")
	done(start != end and zoomed and overlay.visible)
