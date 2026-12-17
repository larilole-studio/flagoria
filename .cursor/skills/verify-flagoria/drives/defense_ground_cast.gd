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
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.TOWER)
	var finger := root.get_final_transform() * (center + Vector2(0, 64))
	var drag := to_window(map, map.map_to_local(anchor)) - to_window(map, map.map_to_local(origin))
	await BuildDrag.drag_touch(self, finger, finger + drag)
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
