## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	await grant_resources()
	await hold("ui_down", 12)
	await tap_key(KEY_3)
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.WALL)
	var gate := _find_starter(interaction, map)
	if gate == Vector2i.MAX:
		printerr("wall_gate: no supported starter in reach")
		done(false)
		return
	step("place the palisade starter through the Wall tool")
	var origin := to_window(map, map.map_to_local(interaction.build.cost_cell))
	var target := to_window(map, map.map_to_local(gate))
	await BuildDrag.drag_touch(self, origin, target)
	await click("CanvasLayer1/WallAction")
	if not map.has_wall(gate):
		printerr("wall_gate: wall placement failed at ", gate)
		done(false)
		return
	step("place a tower to return to normal play")
	if not await _place_tower(interaction, map, gate):
		printerr("wall_gate: could not place a tower near the wall")
		done(false)
		return
	var plain := map.get_cell_atlas_coords(FOLIAGE_LAYER, gate)
	await snapshot("plain-wall")
	step("double-click the wall in normal play to convert it into a gate")
	await _double_press(map, gate, true)
	var names := [TileCatalog.PALISADE_GATE_H, TileCatalog.PALISADE_GATE_V]
	var made_gate := await wait_until(
		func() -> bool: return map.get_cell_atlas_coords(FOLIAGE_LAYER, gate) in names, 1.0
	)
	await snapshot("mouse-gate" if made_gate else "mouse-leaves-wall")
	if not made_gate:
		done(false)
		return
	step("double-tap the gate to restore the wall")
	await _double_press(map, gate, false)
	var restored := await wait_until(
		func() -> bool: return map.get_cell_atlas_coords(FOLIAGE_LAYER, gate) == plain, 1.0
	)
	await snapshot("restored-wall")
	if not restored:
		done(false)
		return
	step("double-tap the wall to make a gate again")
	await _double_press(map, gate, false)
	var touch_gate := await wait_until(
		func() -> bool: return map.get_cell_atlas_coords(FOLIAGE_LAYER, gate) in names, 1.0
	)
	await snapshot("touch-gate" if touch_gate else "touch-leaves-wall")
	done(touch_gate)


func _place_tower(interaction: Interaction, map: TileMap, wall: Vector2i) -> bool:
	var tower := StructurePlacer.load_named("tower_wood")
	for y in range(6, -5, -1):
		for x in range(-4, 8):
			if y < 5 and absi(x) < 3:
				continue
			var cell := wall + Vector2i(x, y)
			if (
				not interaction.in_reach(cell)
				or not map.can_place_structure(tower, cell).is_empty()
			):
				continue
			await click("CanvasLayer1/BuildingsButton")
			await _choose_building(BuildPlacement.Tool.TOWER)
			var origin := to_window(map, map.map_to_local(interaction.build.cost_cell))
			var target := to_window(map, map.map_to_local(cell))
			await BuildDrag.drag_touch(self, origin, target)
			return (
				map.structure_placement_at(cell).get("name") == "tower_wood"
				and interaction.mode == Interaction.Mode.COMBAT
			)
	return false


func _double_press(map: TileMap, cell: Vector2i, mouse: bool) -> void:
	var at := to_window(map, map.map_to_local(cell))
	for second in [false, true]:
		for pressed in [true, false]:
			if mouse:
				var button := InputEventMouseButton.new()
				button.position = at
				button.global_position = at
				button.button_index = MOUSE_BUTTON_LEFT
				button.pressed = pressed
				button.double_click = second and pressed
				Input.parse_input_event(button)
			else:
				var touch := InputEventScreenTouch.new()
				touch.position = at
				touch.pressed = pressed
				touch.double_tap = second and pressed
				Input.parse_input_event(touch)
			await process_frame
			await process_frame


func _find_starter(interaction: Interaction, map: TileMap) -> Vector2i:
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var placer := ConstructionPlacer.new(map)
	for y in range(-3, 4):
		for x in range(-3, 4):
			var cell := origin + Vector2i(x, y)
			if (
				interaction.in_reach(cell)
				and placer.can_place_geometry(BuildCosts.WALL_BLOCK, [cell]).is_empty()
			):
				return cell
	return Vector2i.MAX
