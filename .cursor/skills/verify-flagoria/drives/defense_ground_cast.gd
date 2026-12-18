extends "res://.cursor/skills/verify-flagoria/drives/build_ballista.gd"
## launch: --seed 11

const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")


func after_place(map: TileMap, ballista: Vector2i) -> bool:
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var player := hero() as CharacterBody2D
	var from := map.local_to_map(map.to_local(player.global_position))
	var center := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	var anchor := bastion_site(map, interaction, origin)
	if anchor == Vector2i.MAX:
		var nearby := _walkable_site(map, from)
		if nearby.is_empty():
			printerr("defense ground cast: no reachable bastion site")
			return false
		step("walk to a clear second tower plot")
		anchor = nearby.anchor
		for cell: Vector2i in nearby.route:
			if not await WalkCells.walk(self, map, player, cell):
				return false
	step("place the bastion beside the ballista")
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.TOWER)
	origin = map.local_to_map(map.to_local(interaction.to_world(center)))
	if interaction.build.has_pointer_origin():
		origin = interaction.build.cost_cell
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

	if not interaction.in_reach(ballista):
		var current := map.local_to_map(map.to_local(player.global_position))
		var route := WalkCells.route(map, current, from, get_multiplayer().get_unique_id())
		if not await _walk_route(map, player, route):
			printerr("defense ground cast: no route back to the ballista")
			return false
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


func _walkable_site(map: TileMap, from: Vector2i) -> Dictionary:
	var placer := ConstructionPlacer.new(map)
	var owner := get_multiplayer().get_unique_id()
	for radius in range(1, 15):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var anchor := from + Vector2i(x, y)
				if not placer.can_place_geometry(BuildCosts.TOWER, [anchor]).is_empty():
					continue
				var stand := anchor + Vector2i(0, 2)
				var route := WalkCells.route(map, from, stand, owner)
				if not route.is_empty():
					return {"anchor": anchor, "route": route.slice(1)}
	return {}


func _walk_route(map: TileMap, player: CharacterBody2D, route: Array[Vector2i]) -> bool:
	if route.is_empty():
		return false
	for cell: Vector2i in route.slice(1):
		if not await WalkCells.walk(self, map, player, cell):
			return false
	return true
