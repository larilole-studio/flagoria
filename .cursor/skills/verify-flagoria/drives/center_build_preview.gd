extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42
## Retry a refused Tower, and place consecutive plank runs without reselecting.

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")


func host_from_menu() -> void:
	var params: MapGenParams = root.get_node("MapGen").params
	params.set_island_size(MapGenParams.MEDIUM)
	await super.host_from_menu()


func run() -> void:
	if not await start_game():
		return
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	step("pick Tower without touching the playfield")
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.TOWER)
	var center := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	if not _preview_at(interaction, origin):
		printerr("center build preview: expected a Tower refusal at center cell %s" % [origin])
		done(false)
		return
	if not _edge_control_is_clear("CanvasLayer1/BuildTargetStrip", center):
		done(false)
		return
	await snapshot("centered-tower-warning")

	step("drag from away from the preview")
	var target := origin + Vector2i(4, 0)
	var delta := to_window(map, map.map_to_local(target)) - to_window(map, map.map_to_local(origin))
	var finger := root.get_final_transform() * (center + Vector2(-60, -64))
	var end := finger + delta
	var count: int = map.placed_structures().size()
	var result := [false]
	await BuildDrag.drag_touch(
		self,
		finger,
		end,
		func() -> void:
			var end_viewport := root.get_final_transform().affine_inverse() * end
			var finger_cell := map.local_to_map(map.to_local(interaction.to_world(end_viewport)))
			result[0] = (
				_preview_at(interaction, target) and not interaction.build.cells.has(finger_cell)
			)
			if result[0]:
				await snapshot("tower-after-relative-drag")
	)
	if (
		not result[0]
		or interaction.mode != Interaction.Mode.INTERACT
		or interaction.build.tool != BuildPlacement.Tool.TOWER
		or map.placed_structures().size() != count
	):
		printerr("center build preview: the refused drag did not keep Tower armed")
		done(false)
		return

	done(
		(
			await _place_bridges(interaction, map, center)
			and await _place_tower(interaction, map, center, origin)
		)
	)


func _place_bridges(interaction: Interaction, map: TileMap, center: Vector2) -> bool:
	step("grant wood and select Plank beside the western shore")
	await grant_resources()
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.PLANK)
	step("drag west to place the first bridge run")
	var first := await _place_plank_preview(interaction, map, center, Vector2i(-6, 0), "plank")
	if first.is_empty():
		return false
	step("walk onto the deck and turn north with Plank still selected")
	if not await WalkCells.walk(self, map, hero() as CharacterBody2D, first.back()):
		return false
	return not (
		(await _place_plank_preview(interaction, map, center, Vector2i(0, -4), "plank-extension"))
		. is_empty()
	)


func _place_plank_preview(
	interaction: Interaction, map: TileMap, center: Vector2, offset: Vector2i, label: String
) -> Array[Vector2i]:
	var inventory := current_scene.get_node(INVENTORY) as Inventory
	var wood_before := inventory.count_of(Inventory.WOOD)
	var strip: Control = current_scene.get_node("CanvasLayer1/BuildTargetStrip")
	var from := root.get_final_transform() * center
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	var endpoint := origin + offset
	var delta := (
		to_window(map, map.map_to_local(endpoint)) - to_window(map, map.map_to_local(origin))
	)
	var green: Array[Vector2i] = []
	var red: Array[Vector2i] = []
	await BuildDrag.drag_touch(
		self,
		from,
		from + delta,
		func() -> void:
			var build := interaction.build
			for i in build.cells.size():
				if build.cell_ok[i]:
					green.append(build.cells[i])
				elif not map.has_bridge(build.cells[i]):
					red.append(build.cells[i])
			# The bridge tool hides its placement strip; only the cost is checked.
			if build.cost != green.size() or strip.visible:
				green.clear()
			await snapshot(label + "-preview")
	)
	if (
		green.size() < 2
		or (label == "plank" and red.is_empty())
		or red.any(map.has_bridge)
		or not green.all(map.has_bridge)
		or inventory.count_of(Inventory.WOOD) != wood_before - green.size()
		or interaction.mode != Interaction.Mode.INTERACT
		or interaction.build.tool != BuildPlacement.Tool.PLANK
	):
		printerr("plank preview: placed cells or wood charge differed from the green run")
		return []
	await snapshot(label + "-placed")
	return green


func _place_tower(interaction: Interaction, map: TileMap, center: Vector2, near: Vector2i) -> bool:
	step("walk to a clear tower plot and release the funded preview")
	var tower := StructurePlacer.load_named("tower_wood")
	var player := hero() as CharacterBody2D
	var from := map.local_to_map(map.to_local(player.global_position))
	for radius in range(1, 13):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var anchor := near + Vector2i(x, y)
				if not map.can_place_structure(tower, anchor).is_empty():
					continue
				var stand := anchor + Vector2i(0, 2)
				var route := WalkCells.route(map, from, stand, get_multiplayer().get_unique_id())
				if route.is_empty():
					continue
				for cell: Vector2i in route.slice(1):
					if not await WalkCells.walk(self, map, player, cell):
						return false
				await click("CanvasLayer1/BuildingsButton")
				await _choose_building(BuildPlacement.Tool.TOWER)
				var origin := interaction.build.cost_cell
				var delta := to_window(map, map.map_to_local(anchor))
				delta -= to_window(map, map.map_to_local(origin))
				var finger := root.get_final_transform() * (center + Vector2(-60, -64))
				await BuildDrag.drag_touch(self, finger, finger + delta)
				if (
					map.structure_placement_at(anchor).get("name") != "tower_wood"
					or interaction.mode != Interaction.Mode.COMBAT
					or interaction.build.tracks_pointer()
					or current_scene.get_node("CanvasLayer1/BuildTargetStrip").visible
				):
					printerr("center build preview: Tower did not place and return to normal play")
					return false
				await snapshot("tower-placed-combat")
				return true
	printerr("center build preview: no reachable tower plot")
	return false


func _preview_at(interaction: Interaction, anchor: Vector2i) -> bool:
	var expected := interaction.get_canvas_transform() * interaction.cell_center(anchor)
	var build := interaction.build
	return (
		build.tool == BuildPlacement.Tool.TOWER
		and build.cells.has(anchor)
		and build.cost_viewport.is_equal_approx(expected)
		and ConstructionPlacer.NOT_ENOUGH_WOOD in build.reasons
	)
