## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const HUD := "CanvasLayer1/"
const WALL_ACTION := HUD + "WallAction"
const STRIP := HUD + "BuildTargetStrip"


func run() -> void:
	var size := OS.get_environment("VERIFY_WINDOW_SIZE").split("x")
	var requested_size := root.size
	if size.size() == 2:
		requested_size = Vector2i(int(size[0]), int(size[1]))
		root.size = requested_size
	if not await start_game():
		return
	step("wall placement at %s" % root.size)
	if size.size() == 2 and root.size != requested_size:
		_fail("free_form_walls: expected window size %s" % requested_size)
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	await grant_resources()
	await hold("ui_down", 12)
	await toggle_mode()
	await click(HUD + "BuildingsButton")
	await _choose_building(BuildPlacement.Tool.WALL)
	if not _starter_centered(interaction):
		printerr("free_form_walls: starter did not open at the snapped viewport center")
		done(false)
		return
	await snapshot("centered-starter")
	var run_cells := _site(interaction, map)
	if run_cells.size() != 3:
		printerr("free_form_walls: no supported three-cell site in reach")
		done(false)
		return
	var wood := inventory.count_of(Inventory.WOOD)
	if not await _place_walls(interaction, run_cells, wood):
		done(false)
		return
	var unsupported := run_cells[0] + (run_cells[1] - run_cells[0]) * 4
	if (
		not await _check_follow_on(interaction, unsupported, wood - 9)
		or not await _check_mouse_aim(interaction)
	):
		done(false)
		return
	step("cancel wall placement by leaving interact mode")
	await toggle_mode()
	done(interaction.build.cells.is_empty() and inventory.count_of(Inventory.WOOD) == wood - 9)


func _place_walls(interaction: Interaction, run_cells: Array[Vector2i], wood: int) -> bool:
	var map := interaction.world_map
	var inventory := interaction.build.available_inventory()
	var starter := run_cells[0]
	var end := to_window(map, map.map_to_local(starter))
	var delta := end - to_window(map, map.map_to_local(interaction.build.cells[0]))
	var from := _open_playfield(interaction, delta)
	if not from.is_finite() or not await _press_keeps_preview(interaction, from):
		return false
	var positioning := [false]
	step("drag to position the starter")
	await BuildDrag.drag_touch(
		self,
		from,
		from + delta,
		func() -> void:
			positioning[0] = (
				interaction.build.cells == [starter]
				and interaction.build.cost == 2
				and _edge_control_is_clear(STRIP, interaction.build.cost_viewport)
				and _edge_control_is_clear(WALL_ACTION, interaction.build.cost_viewport)
			)
			await snapshot("position-drag")
	)
	if not positioning[0] or map.has_wall(starter) or inventory.count_of(Inventory.WOOD) != wood:
		printerr("free_form_walls: positioning must quote one tile without spending wood")
		return false

	step("place the quoted starter")
	await snapshot("place-ready")
	await _touch_wall_action()
	if (
		not map.has_wall(starter)
		or inventory.count_of(Inventory.WOOD) != wood - 3
		or not _edge_control_is_clear(WALL_ACTION, interaction.build.cost_viewport)
	):
		return false
	await snapshot("starter-confirmed")

	step("enable Extend and drag two more blocks from the tip")
	await click(WALL_ACTION)
	var extension_delta := to_window(map, map.map_to_local(run_cells[2])) - end
	var extension_from := _open_playfield(interaction, extension_delta)
	if not extension_from.is_finite():
		return false
	var extending := [false]
	await BuildDrag.drag_touch(
		self,
		extension_from,
		extension_from + extension_delta,
		func() -> void:
			extending[0] = (
				interaction.build.cells == run_cells.slice(1)
				and interaction.build.cost == 4
				and _edge_control_is_clear(WALL_ACTION, interaction.build.cost_viewport)
			)
			await snapshot("extend-drag")
	)
	return (
		extending[0]
		and inventory.count_of(Inventory.WOOD) == wood - 9
		and run_cells.all(func(cell: Vector2i) -> bool: return map.has_wall(cell))
	)


func _check_follow_on(interaction: Interaction, unsupported: Vector2i, wood: int) -> bool:
	var map := interaction.world_map
	step("return to Position and try an unsupported starter")
	await click(WALL_ACTION)
	if not _starter_centered(interaction):
		printerr("free_form_walls: returning to Position did not center the starter")
		return false
	await snapshot("centered-follow-on-starter")
	var offset := (
		to_window(map, map.map_to_local(unsupported))
		- to_window(map, map.map_to_local(interaction.build.cells[0]))
	)
	var remote := _open_playfield(interaction, offset)
	if not remote.is_finite() or not await _press_keeps_preview(interaction, remote):
		return false
	await BuildDrag.drag_touch(self, remote, remote + offset)
	await snapshot("return-to-position")
	var action: Button = current_scene.get_node(WALL_ACTION)
	var refused := (
		action.disabled
		and _edge_control_is_clear(WALL_ACTION, interaction.build.cost_viewport)
		and _edge_control_is_clear(STRIP, interaction.build.cost_viewport)
	)
	await click(WALL_ACTION)
	return (
		refused
		and interaction.build.cells == [unsupported]
		and not interaction.build.reasons.is_empty()
		and not map.has_wall(unsupported)
		and interaction.build.available_inventory().count_of(Inventory.WOOD) == wood
	)


func _check_mouse_aim(interaction: Interaction) -> bool:
	step("desktop mouse still aims directly at the pointer")
	var map := interaction.world_map
	var cell := interaction.build.cells[0]
	var delta := (
		to_window(map, map.map_to_local(cell + Vector2i.RIGHT))
		- to_window(map, map.map_to_local(cell))
	)
	var mouse_at := _open_playfield(interaction, delta)
	if not mouse_at.is_finite():
		return false
	var unscale := root.get_final_transform().affine_inverse()
	await _mouse_button(mouse_at, true)
	var aimed_at_press := interaction.build.cells == [interaction.build.cell_at(unscale * mouse_at)]
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = mouse_at + delta
	motion.global_position = motion.position
	motion.relative = delta
	Input.parse_input_event(motion)
	await process_frame
	var target := interaction.build.cell_at(unscale * motion.position)
	var aimed_at_drag := interaction.build.cells == [target]
	await _mouse_button(motion.position, false)
	if not aimed_at_press or not aimed_at_drag or interaction.build.cells != [target]:
		printerr("free_form_walls: desktop mouse lost its absolute aim")
		return false
	return true


func _mouse_button(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = pressed
	Input.parse_input_event(event)
	await process_frame
	await process_frame


func _starter_centered(interaction: Interaction) -> bool:
	var center := root.get_visible_rect().get_center()
	return interaction.build.cells == [interaction.build.cell_at(center)]


func _open_playfield(interaction: Interaction, delta: Vector2) -> Vector2:
	var rect := root.get_visible_rect()
	var stretch := root.get_final_transform()
	var target := stretch * interaction.build.cost_viewport
	for y in [0.2, 0.35, 0.65, 0.8]:
		for x in [0.2, 0.35, 0.65, 0.8]:
			var point := rect.position + rect.size * Vector2(x, y)
			var window := stretch * point
			if (
				window.distance_to(target) >= float(mini(root.size.x, root.size.y)) * 0.15
				and not interaction.touch_on_hud(point)
				and rect.has_point(stretch.affine_inverse() * (window + delta))
			):
				return window
	printerr("free_form_walls: no remote open playfield for drag")
	return Vector2.INF


func _press_keeps_preview(interaction: Interaction, at: Vector2) -> bool:
	var expected := interaction.build.cells.duplicate()
	await _touch_at(at, true)
	var held := interaction.build.cells == expected
	await _touch_at(at, false)
	if not held or interaction.build.cells != expected:
		printerr("free_form_walls: preview jumped on remote touch-down")
		return false
	return true


func _touch_wall_action() -> void:
	var button: Button = current_scene.get_node(WALL_ACTION)
	var at := to_window(button, button.size / 2.0)
	for pressed in [true, false]:
		await _touch_at(at, pressed)


func _touch_at(at: Vector2, pressed: bool) -> void:
	var contact := InputEventScreenTouch.new()
	contact.position = at
	contact.pressed = pressed
	Input.parse_input_event(contact)
	await process_frame
	await process_frame


func _site(interaction: Interaction, map: TileMap) -> Array[Vector2i]:
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var placer := ConstructionPlacer.new(map)
	for y in range(-4, 5):
		for x in range(-4, 5):
			var first := origin + Vector2i(x, y)
			if (
				first == interaction.build.cost_cell
				or not interaction.in_reach(first)
				or not placer.can_place_geometry(BuildCosts.WALL_BLOCK, [first]).is_empty()
			):
				continue
			for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var last := first + direction * 2
				var cells: Array[Vector2i] = [first, first + direction, last]
				if (
					interaction.in_reach(last)
					and placer.can_place_geometry(BuildCosts.WALL_BLOCK, cells).is_empty()
				):
					return cells
	return []
