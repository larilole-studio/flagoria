extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49
## Walk, chop the nearest plant, save, leave, and load that world.
## before_save and loaded record the chart and show the same western terrain.

const WORLDS := "CanvasLayer2/MainMenu/MarginContainer/VBoxContainer/WorldsButton"
const MAIN_MENU_BUTTON := "CanvasLayer1/InGameMenu/Pause/Panel/Margin/VBox/MainMenu"
const STATUS := "CanvasLayer1/InGameMenu/Pause/Panel/Margin/VBox/Status"
const LIST := "CanvasLayer2/WorldsPanel/Margin/VBox/Body/ListInset/Scroll/List"
const LOAD := "CanvasLayer2/WorldsPanel/Margin/VBox/Body/Actions/Load"

var _western_cells: Array[Vector2i] = []


func run() -> void:
	step("play")
	if not await start_game():
		done(false)
		return
	var origin := hero().global_position
	# Seed 49 puts a plant next to the spawn. Chop that before walking away.
	var cell := _nearest_plant()
	if cell == Vector2i.ZERO or not await _chop(cell):
		done(false)
		return
	await hold("ui_left", 45)
	await hold("ui_right", 65)
	await hold("ui_up", 25)
	if hero().global_position.distance_to(origin) < 24.0:
		await hold("ui_left", 40)
		await hold("ui_down", 25)
	var wood: int = current_scene.get_node(INVENTORY).count_of(Inventory.WOOD)
	if wood < 1 or hero().global_position.distance_to(origin) < 24.0:
		printerr(
			"player save: wood %s moved %s" % [wood, hero().global_position.distance_to(origin)]
		)
		done(false)
		return
	# Backtrack east so part of the western coast stays visible beyond the
	# draw window at the resting position.
	if not await wait_until(func() -> bool: return hero().velocity.is_zero_approx(), 3.0):
		printerr("player save: westward movement did not settle")
		done(false)
		return
	await hold("ui_right", 17)
	if not await wait_until(func() -> bool: return hero().velocity.is_zero_approx(), 3.0):
		printerr("player save: final movement did not settle")
		done(false)
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var chart: MapChart = current_scene.get_node(MAP_CHART)
	var cell_at_save := map.local_to_map(map.to_local(hero().global_position))
	if not await wait_until(
		func() -> bool:
			return (
				chart.explored.is_explored(cell_at_save + Vector2i.LEFT * ExploredMap.REVEAL_RADIUS)
				and chart.explored.is_explored(
					cell_at_save + Vector2i.RIGHT * ExploredMap.REVEAL_RADIUS
				)
			),
		5.0
	):
		printerr("player save: the final position was not charted")
		done(false)
		return
	var before := _progress()
	_western_cells = _visible_western_cells(map, cell_at_save)
	if _western_cells.is_empty():
		printerr("player save: no drawn western terrain outside the current draw window")
		done(false)
		return
	var west := _western_ground(map)
	await snapshot("before_save")

	step("save")
	if not await menu_save():
		printerr("player save: Save did not open")
		done(false)
		return
	var status: Label = current_scene.get_node(STATUS)
	if not await wait_until(func() -> bool: return status.text.begins_with("Saved:"), 5.0):
		printerr("player save: status '%s'" % status.text)
		done(false)
		return
	var saved_spot := _saved_spot()
	await snapshot("saved")
	if not await _leave() or not await _open_worlds():
		done(false)
		return

	step("load")
	var list: ItemList = current_scene.get_node(LIST)
	if list.item_count < 1 or not await _click_item(list, 0):
		printerr("player save: the list has %d rows" % list.item_count)
		done(false)
		return
	await click(LOAD)
	if not await wait_until(func() -> bool: return hero() != null, START_TIMEOUT_S):
		printerr("player save: the loaded world did not start")
		done(false)
		return
	var loaded_map: TileMap = current_scene.get_node(WORLD_MAP)
	var window_edge := cell_at_save - Vector2i(loaded_map.chunk_width / 2, 0)
	if not await wait_until(func() -> bool: return loaded_map.is_drawn(window_edge), 5.0):
		printerr("player save: the terrain draw window did not load")
		done(false)
		return
	var after := _progress()
	var restored_west := _western_ground(loaded_map)
	await snapshot("loaded")
	var position_ok := (
		saved_spot.is_finite()
		and saved_spot.distance_to(before["position"]) <= 1.0
		and saved_spot.distance_to(after["position"]) <= 1.0
	)
	var ok: bool = (
		position_ok
		and before["wood"] == after["wood"]
		and before["health"] == after["health"]
		and before["score"] == after["score"]
		and before["map_state"] == after["map_state"]
		and west == restored_west
	)
	if west != restored_west:
		var changed := 0
		for key in west:
			if west[key] != restored_west[key]:
				changed += 1
		printerr(
			(
				"player save: %d of %d drawn western cells are missing or changed"
				% [changed, west.size()]
			)
		)
	if not position_ok:
		printerr(
			(
				"player save: before %s saved %s loaded %s"
				% [before["position"], saved_spot, after["position"]]
			)
		)
	for field in ["wood", "health", "score", "map_state"]:
		if before[field] != after[field]:
			printerr("player save: '%s' changed after load" % field)
	if ok:
		print("player save: exact map sets restored, %d western cells still drawn" % west.size())
	done(ok)


func _saved_spot() -> Vector2:
	var result := MapSave.load_world(MapSave.path_for(str(current_scene.save_name)))
	var world := result.get("world") as WorldSave
	var spot: Variant = PlayerSave.position_of(world.player) if world != null else null
	return spot if spot is Vector2 else Vector2.INF


func _progress() -> Dictionary:
	var h := hero()
	return {
		"position": h.global_position,
		"health": h.health.health,
		"wood": current_scene.get_node(INVENTORY).count_of(Inventory.WOOD),
		"score": current_scene.get_node("Points").total_of(int(str(h.name))),
		"map_state": PlayerSave.capture_map(current_scene),
	}


func snapshot_state() -> Dictionary:
	var state := super.snapshot_state()
	state["persistent_map"] = PlayerSave.capture_map(current_scene)
	state["western_ground"] = _western_ground(current_scene.get_node(WORLD_MAP))
	return state


func _visible_western_cells(map: TileMap, center: Vector2i) -> Array[Vector2i]:
	# The fresh draw window stops before this strip. Earlier movement can
	# paint it while the strip is still within the saved position's camera.
	var view := map.get_viewport_rect()
	var to_map := map.get_global_transform_with_canvas().affine_inverse()
	var lo := map.local_to_map(to_map * view.position)
	var hi := map.local_to_map(to_map * view.end)
	var cells: Array[Vector2i] = []
	for x in range(lo.x + 1, center.x - map.chunk_width / 2):
		for y in range(lo.y + 1, hi.y):
			var cell := Vector2i(x, y)
			if map.is_drawn(cell):
				cells.append(cell)
	return cells


func _western_ground(map: TileMap) -> Dictionary:
	var ground := {}
	for cell in _western_cells:
		var atlas := map.get_cell_atlas_coords(0, cell)
		# Painted sea has no ground atlas entry but still counts as drawn.
		ground[WorldSave.cell_key(cell)] = [atlas.x, atlas.y] if map.is_drawn(cell) else null
	return ground


func _leave() -> bool:
	await click(MENU_BUTTON)
	var panel: Control = current_scene.get_node(MENU_PANEL)
	if not await wait_until(func() -> bool: return panel.is_visible_in_tree(), 5.0):
		printerr("player save: the menu did not open")
		return false
	await click(MAIN_MENU_BUTTON)
	return await wait_until(
		func() -> bool:
			return current_scene != null and current_scene.has_node(WORLDS) and hero() == null,
		15.0
	)


func _open_worlds() -> bool:
	await click(WORLDS)
	return await wait_until(
		func() -> bool:
			return (
				current_scene.has_node(LIST) and current_scene.get_node(LIST).is_visible_in_tree()
			),
		5.0
	)


func _click_item(list: ItemList, index: int) -> bool:
	for _i in 10:
		if list.get_item_rect(index).size.y > 1.0:
			break
		await process_frame
	var rect := list.get_item_rect(index)
	if rect.size.y <= 1.0:
		printerr("player save: row %d has no rect" % index)
		return false
	await _click_at(list, rect.position + rect.size * 0.5)
	return list.get_selected_items().has(index)


func _click_at(item: CanvasItem, local: Vector2) -> void:
	var at := to_window(item, local)
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	await process_frame
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func _nearest_plant() -> Vector2i:
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var origin: Vector2i = map.local_to_map(map.to_local(hero().global_position))
	var best := Vector2i.ZERO
	var best_d := INF
	for y in range(-16, 17):
		for x in range(-16, 17):
			var cell := origin + Vector2i(x, y)
			if map.choppable(cell) == null:
				continue
			var d: float = hero().global_position.distance_to(map.to_global(map.map_to_local(cell)))
			if d < best_d and d <= 240.0:
				best = cell
				best_d = d
	return best if best_d < INF else Vector2i.ZERO


func _chop(cell: Vector2i) -> bool:
	await toggle_mode()
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var delta: Vector2 = map.to_global(map.map_to_local(cell)) - hero().global_position
	var reach: Vector2 = delta.normalized() * minf(delta.length() + 20.0, 240.0)
	var button: CanvasItem = current_scene.get_node("CanvasLayer1/TouchScreenButton")
	var origin := to_window(button, button._shape_center())
	var here := to_window(hero(), Vector2.ZERO)
	var there := to_window(hero(), hero().to_local(hero().global_position + reach))
	var end := origin + (there - here)
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = origin
	Input.parse_input_event(press)
	await process_frame
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = end
	drag.relative = end - origin
	Input.parse_input_event(drag)
	await process_frame
	var lift := InputEventScreenTouch.new()
	lift.index = 0
	lift.pressed = false
	lift.position = end
	Input.parse_input_event(lift)
	await process_frame
	var ok := await wait_until(func() -> bool: return map.choppable(cell) == null, 6.0)
	if not ok:
		printerr("player save: the plant at %s was not cut" % cell)
	return ok
