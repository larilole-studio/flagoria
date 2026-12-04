extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11
## Host from Worlds, build a plank crossing, and walk to the next island.

const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const SHORE := Vector2i(46, 112)
const DIRECTION := Vector2i.DOWN
const GAP := 4

var _map: TileMap


func host_from_menu() -> void:
	# Use the lowest available mob density so this drive can focus on crossing.
	await click(WORLDS_BUTTON)
	var rate: HSlider = current_scene.get_node(
		WORLDS_VIEW + "/Body/GameplayScroll/Rows/MobRateRow/MobRate"
	)
	var at := to_window(rate, Vector2(1.0, rate.size.y * 0.5))
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
		await process_frame
	await click(HOST_BUTTON)


func run() -> void:
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	step("start at the home island castle")
	var front: Vector2i = _map.resolve_player_spawn()
	var gate: Dictionary = _map.structure_placement_at(front + Vector2i.UP)
	if gate.get("name") != "castle" or not current_scene.world_params.starter_wood:
		_fail("home island: expected a starting castle and starter wood")
		return
	await snapshot("home-island")

	step("walk to the home shore and select Plank")
	await grant_resources()
	if not await _walk_to(SHORE):
		_fail("home island: could not walk from the castle to the shore")
		return
	await toggle_mode()
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.PLANK)
	await snapshot("home-shore")

	step("build a plank crossing to the next island")
	await _drag_to(SHORE + DIRECTION * GAP)
	for i in range(1, GAP + 1):
		if not _map.has_bridge(SHORE + DIRECTION * i):
			_fail("home island: missing plank %d of %d" % [i, GAP])
			return

	step("land on the neighbouring island")
	var far_shore := SHORE + DIRECTION * (GAP + 1)
	if not await _walk_to(far_shore) or not _map.is_walkable_land(far_shore):
		_fail("home island: could not walk off the bridge onto the next island")
		return
	await snapshot("neighboring-island")
	done(true)


func _walk_to(cell: Vector2i) -> bool:
	var feet: Node2D = hero().get_node("CollisionShape2D")
	var start := _map.local_to_map(_map.to_local(feet.global_position))
	var route := Walk.route(_map, start, cell, get_multiplayer().get_unique_id())
	if route.is_empty():
		return false
	var i := 1
	while i < route.size():
		var direction := route[i] - route[i - 1]
		var last := i
		while (
			last + 1 < route.size() and last - i < 4 and route[last + 1] - route[last] == direction
		):
			last += 1
		if not await Walk.walk(self, _map, hero(), route[last]):
			await snapshot("blocked-route")
			return false
		i = last + 1
	return true


func _drag_to(cell: Vector2i) -> void:
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var center := root.get_visible_rect().get_center()
	var origin := _map.local_to_map(_map.to_local(interaction.to_world(center)))
	var delta := (
		to_window(_map, _map.map_to_local(cell)) - to_window(_map, _map.map_to_local(origin))
	)
	var finger := root.get_final_transform() * (center + Vector2(0, -36))
	await BuildDrag.drag_touch(self, finger, finger + delta)
