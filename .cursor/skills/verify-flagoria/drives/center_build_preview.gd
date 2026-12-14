extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42
## Move a Tower preview, then drag and place an affordable plank run.

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")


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
	if not result[0]:
		printerr("center build preview: the warning and footprint did not follow the drag delta")
		done(false)
		return
	done(await _place_plank_preview(interaction, map, center))


func _place_plank_preview(interaction: Interaction, map: TileMap, center: Vector2) -> bool:
	step("grant wood and select Plank beside the western shore")
	await grant_resources()
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.PLANK)
	var inventory := current_scene.get_node(INVENTORY) as Inventory
	var wood_before := inventory.count_of(Inventory.WOOD)
	var strip: Control = current_scene.get_node("CanvasLayer1/BuildTargetStrip")
	var from := root.get_final_transform() * center
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	var shoreward := origin + Vector2i(-6, 0)
	var delta := (
		to_window(map, map.map_to_local(shoreward)) - to_window(map, map.map_to_local(origin))
	)
	var green: Array[Vector2i] = []
	var red: Array[Vector2i] = []
	step("drag a straight run and release to buy the green cells")
	await BuildDrag.drag_touch(
		self,
		from,
		from + delta,
		func() -> void:
			var build := interaction.build
			for i in build.cells.size():
				if build.cell_ok[i]:
					green.append(build.cells[i])
				else:
					red.append(build.cells[i])
			# The bridge tool hides its placement strip; only the cost is checked.
			if build.cost != green.size() or strip.visible:
				green.clear()
			await snapshot("plank-preview")
	)
	if (
		green.size() < 2
		or red.is_empty()
		or not green.all(map.has_bridge)
		or red.any(map.has_bridge)
		or inventory.count_of(Inventory.WOOD) != wood_before - green.size()
	):
		printerr("plank preview: placed cells or wood charge differed from the green run")
		return false
	await snapshot("plank-placed")
	return true


func _preview_at(interaction: Interaction, anchor: Vector2i) -> bool:
	var expected := interaction.get_canvas_transform() * interaction.cell_center(anchor)
	var build := interaction.build
	return (
		build.tool == BuildPlacement.Tool.TOWER
		and build.cells.has(anchor)
		and build.cost_viewport.is_equal_approx(expected)
		and ConstructionPlacer.NOT_ENOUGH_WOOD in build.reasons
	)
