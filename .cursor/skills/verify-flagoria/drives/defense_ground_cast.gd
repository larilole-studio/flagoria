extends "res://.cursor/skills/verify-flagoria/drives/build_ballista.gd"
## launch: --seed 11


func after_place(map: TileMap, ballista: Vector2i) -> bool:
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var center := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	var anchor := bastion_site(map, interaction, origin)
	var moved := anchor == Vector2i.MAX
	if moved:
		step("walk south to a clear bastion site")
		await hold("ui_down", 18)
		origin = map.local_to_map(map.to_local(interaction.to_world(center)))
		anchor = bastion_site(map, interaction, origin)
	if anchor == Vector2i.MAX:
		printerr("defense ground cast: no reachable bastion site")
		return false
	step("place the bastion beside the ballista")
	if interaction.mode != Interaction.Mode.INTERACT:
		await toggle_mode()
	await _touch_control(current_scene.get_node(BUILDINGS))
	var picker: RadialMenu = current_scene.get_node(BuildPlacement.RADIAL_PATH)
	var tower := BuildToolRow.picker_tools().find(BuildPlacement.Tool.TOWER)
	var tower_at := root.get_final_transform() * picker.option_position(tower)
	await _touch_at(tower_at)
	await _touch_at(tower_at)
	if not await wait_until(
		func() -> bool:
			return not picker.visible and interaction.build.tool == BuildPlacement.Tool.TOWER,
		2.0
	):
		return false
	for finger in 2:
		var cancel := InputEventScreenTouch.new()
		cancel.index = finger
		cancel.canceled = true
		Input.parse_input_event(cancel)
	await process_frame
	if interaction.build.has_pointer_origin():
		origin = interaction.build.cost_cell
	var drag_end := root.get_final_transform() * (center + Vector2(-40, 0))
	var drag := to_window(map, map.map_to_local(anchor)) - to_window(map, map.map_to_local(origin))
	await BuildDrag.drag_touch(self, drag_end - drag, drag_end)
	if not await wait_until(
		func() -> bool: return map.structure_placement_at(anchor).get("name") == DefenseStats.WOOD,
		5.0
	):
		printerr("defense ground cast: bastion placement failed")
		return false
	await snapshot("defenses-placed")

	if moved:
		await hold("ui_up", 18)
	step("demolish the ballista")
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.DEMOLISH, 1)
	await tap_cell(ballista)
	if not await wait_until(
		func() -> bool: return map.structure_placement_at(ballista).is_empty(), 5.0
	):
		printerr("defense ground cast: ballista remained after demolition")
		return false
	await snapshot("ballista-demolished")
	return map.structure_placement_at(anchor).get("name") == DefenseStats.WOOD


func bastion_site(map: TileMap, interaction: Interaction, origin: Vector2i) -> Vector2i:
	var placer := ConstructionPlacer.new(map)
	for x in [-3, -4, -5, -2, -1, 0, 1, 2, 3, 4, 5]:
		for y in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5]:
			var cell := origin + Vector2i(x, y)
			if (
				interaction.in_reach(cell)
				and placer.can_place_geometry(BuildCosts.TOWER, [cell]).is_empty()
			):
				return cell
	return Vector2i.MAX
