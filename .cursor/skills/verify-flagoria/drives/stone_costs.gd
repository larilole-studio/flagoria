extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const BUILDINGS := "CanvasLayer1/BuildingsButton"
const PLACEMENT := "CanvasLayer1/BuildTargetStrip"
const ROTATE := "CanvasLayer1/FootprintRotateButton"


func run() -> void:
	if not await start_game():
		return
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	await grant_resources("AddWood")
	var radial: RadialMenu = current_scene.get_node(BuildPlacement.RADIAL_PATH)
	if not await _review_prices(radial):
		done(false)
		return
	await toggle_mode()
	var site := await barracks_site(map, interaction)
	if site.is_empty():
		printerr("stone costs: no reachable barracks site")
		done(false)
		return
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.BARRACKS)
	if radial.visible or interaction.build.tool != BuildPlacement.Tool.BARRACKS:
		printerr("stone costs: Barracks was not selected")
		done(false)
		return
	var anchor := site[1]
	var refused := [false]
	step("refuse a barracks with no stone")
	await drag_preview(
		map,
		interaction,
		anchor,
		func() -> void:
			refused[0] = (
				interaction.build.reasons == [BuildCosts.NOT_ENOUGH_STONE]
				and interaction.build.cells.has(anchor)
				and interaction.build.price == Vector2i(42, 24)
				and _edge_control_is_clear(PLACEMENT, interaction.build.cost_viewport)
				and _edge_control_is_clear(ROTATE, interaction.build.cost_viewport)
				and (
					BuildPreview.label_parts(interaction.build)
					== [
						RoundHudStyle.texture("log"),
						" 42",
						" + ",
						RoundHudStyle.texture("stone"),
						" 24",
						" — ",
						"Short ",
						RoundHudStyle.texture("stone"),
						" 24"
					]
				)
			)
			if not refused[0]:
				printerr(
					"stone costs: preview ",
					interaction.build.reasons,
					" ",
					interaction.build.cells,
					" expected anchor ",
					anchor
				)
			await snapshot("not-enough-stone")
	)
	if (
		not refused[0]
		or not map.structure_placement_at(anchor).is_empty()
		or (BuildCosts.balance(inventory) != Vector2i(100, 0))
	):
		printerr("stone costs: underfunded preview, placement or inventory mismatch")
		done(false)
		return

	await grant_resources()
	var funded := BuildCosts.balance(inventory)
	step("preview and place the funded barracks")
	var valid := [false]
	await drag_preview(
		map,
		interaction,
		anchor,
		func() -> void:
			valid[0] = (
				interaction.build.reasons.is_empty()
				and (interaction.build.price == Vector2i(42, 24))
				and _edge_control_is_clear(PLACEMENT, interaction.build.cost_viewport)
				and _edge_control_is_clear(ROTATE, interaction.build.cost_viewport)
				and (
					BuildPreview.label_parts(interaction.build)
					== [
						RoundHudStyle.texture("log"),
						" 42",
						" + ",
						RoundHudStyle.texture("stone"),
						" 24"
					]
				)
			)
			await snapshot("funded-preview")
	)
	if (
		not valid[0]
		or map.structure_placement_at(anchor).get("name") != "barracks"
		or (BuildCosts.balance(inventory) != funded - Vector2i(42, 24))
	):
		printerr("stone costs: funded preview, placement or charge mismatch")
		done(false)
		return
	await snapshot("barracks-placed")

	await _refund_barracks(radial, interaction, map, inventory, anchor, funded)


func _refund_barracks(
	radial: RadialMenu,
	interaction: Interaction,
	map: TileMap,
	inventory: Inventory,
	anchor: Vector2i,
	funded: Vector2i
) -> void:
	step("demolish the barracks and refund both resources")
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.DEMOLISH)
	if radial.visible or interaction.build.tool != BuildPlacement.Tool.DEMOLISH:
		printerr("stone costs: Demolish was not selected")
		done(false)
		return
	var refundable := [false]
	await tap_cell(
		anchor,
		func() -> void:
			refundable[0] = (
				interaction.build.reasons.is_empty()
				and (interaction.build.price == Vector2i(21, 12))
				and (
					BuildPreview.label_parts(interaction.build)
					== [
						RoundHudStyle.texture("log"),
						" +21",
						" + ",
						RoundHudStyle.texture("stone"),
						" +12"
					]
				)
			)
			await snapshot("demolish-preview")
	)
	await snapshot("barracks-refunded")
	done(
		(
			refundable[0]
			and map.structure_placement_at(anchor).is_empty()
			and (BuildCosts.balance(inventory) == funded - Vector2i(21, 12))
		)
	)


func _review_prices(radial: RadialMenu) -> bool:
	step("single tap shows resource icons and shortage")
	await click(BUILDINGS)
	var wood := RoundHudStyle.texture("log")
	var stone := RoundHudStyle.texture("stone")
	var enough := Color("#F1EAF1")
	var short := Color("#FF636E")
	var prices := [
		[
			BuildPlacement.Tool.BARRACKS,
			[_cost_item(wood, 42, enough), _cost_item(stone, 24, short)],
			"buildings-picker"
		],
		[BuildPlacement.Tool.PLANK, [_cost_item(wood, 1, enough)], "wood-only"],
		[BuildPlacement.Tool.SAWMILL, [_cost_item(stone, 15, short)], "stone-only"],
	]
	for price in prices:
		await _choose_building(price[0], 1)
		if not radial.visible or radial.explanation_cost_items() != price[1]:
			printerr("stone costs: wrong explanation icons, amounts or colors for ", price[0])
			return false
		await snapshot(price[2])
	step("dismiss Buildings with an outside tap")
	await click(MENU_BUTTON)
	if radial.visible or current_scene.get_node(MENU_PANEL).visible:
		printerr("stone costs: outside tap did not dismiss the radial")
		return false
	return true


func _cost_item(icon: Texture2D, amount: int, color: Color) -> Dictionary:
	return {"icon": icon, "amount": amount, "color": color}


func barracks_site(map: TileMap, interaction: Interaction) -> Array[Vector2i]:
	var placer := ConstructionPlacer.new(map)
	for action in ["", "ui_up", "ui_right", "ui_up", "ui_right", "ui_up", "ui_left"]:
		if not action.is_empty():
			await hold(action, 30)
		var center := root.get_visible_rect().get_center()
		var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
		for dx in [4, 5, 3, -4, -5, -3, 0, 1, -1]:
			for dy in [0, -3, 3, -4, 4, -5, 5, -2, 2]:
				var cell := origin + Vector2i(dx, dy)
				if (
					interaction.in_reach(cell)
					and (placer.can_place_geometry(BuildCosts.BARRACKS, [cell]).is_empty())
				):
					return [origin, cell]
	return []


func drag_preview(
	map: TileMap, interaction: Interaction, anchor: Vector2i, inspect: Callable
) -> void:
	var center := root.get_visible_rect().get_center()
	var finger := root.get_final_transform() * (center + Vector2(-60, -64))
	var from := (
		interaction.build.cost_viewport if interaction.build.has_pointer_origin() else center
	)
	var origin := map.local_to_map(map.to_local(interaction.to_world(from)))
	var delta := to_window(map, map.map_to_local(anchor)) - to_window(map, map.map_to_local(origin))
	await BuildDrag.drag_touch(self, finger, finger + delta, inspect)
