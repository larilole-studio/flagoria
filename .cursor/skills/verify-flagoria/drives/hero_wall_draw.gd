extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49
## The hero at the castle gate stands in front of the wall, head included.
## Default landscape and 854x480, then walk past the gate and away from the wall.

const MAP := "World/worldMap"


func run() -> void:
	step("in-front")
	if not await start_game():
		return
	for _i in 5:
		await process_frame
	var map: TileMap = current_scene.get_node(MAP)
	var feet := map.local_to_map(map.to_local(hero().global_position))
	var at_castle: bool = map.structure_placement_at(feet + Vector2i.UP).get("name") == "castle"
	if not at_castle or not _in_front():
		printerr("hero_wall: expected the hero in front of the starting castle")
		done(false)
		return
	await snapshot("in-front")
	step("constrained")
	if not await _resize(854, 480):
		done(false)
		return
	if not _in_front():
		done(false)
		return
	await snapshot("in-front-constrained")
	step("walk past gate")
	var past_gate_x := hero().global_position.x + 16.0
	Input.action_press("ui_right")
	for tick in 36:
		await physics_frame
		if hero().global_position.x >= past_gate_x:
			break
	Input.action_release("ui_right")
	if hero().global_position.x < past_gate_x or not _in_front():
		printerr("hero_wall: expected to walk past the gate in front of the castle")
		done(false)
		return
	await snapshot("past-gate")
	step("clear of wall")
	var start := hero().global_position
	await hold("ui_down", 24)
	if hero().global_position.y <= start.y + 8.0 or hero().z_index != 0:
		printerr("hero_wall: expected to walk clear of the wall and return to z 0")
		done(false)
		return
	await snapshot("clear-of-wall")
	done(true)


func _in_front() -> bool:
	var body := hero()
	var map: TileMap = current_scene.get_node(MAP)
	var front: int = map.get_layer_z_index(6) + 1
	print(
		"hero_wall: z %s want %s window %s" % [body.z_index, front, DisplayServer.window_get_size()]
	)
	if body.z_index != front:
		printerr(
			"hero_wall: the hero is not drawn over the wall (z %s, want %s)" % [body.z_index, front]
		)
		return false
	return true


func _resize(width: int, height: int) -> bool:
	root.size = Vector2i(width, height)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(width, height))
	for _i in 10:
		await process_frame
	var got := DisplayServer.window_get_size()
	print("hero_wall: window %s (asked %dx%d)" % [got, width, height])
	return got.x == width and got.y == height
