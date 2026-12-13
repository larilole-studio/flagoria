extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11
## Place a guard post for 14 wood and 6 stone, save and reload.

const ROTATE_BTN := "CanvasLayer1/BuildPlacementPrompt/Actions/FootprintRotateButton"
const MAIN_MENU_BUTTON := "CanvasLayer1/InGameMenu/Pause/Panel/Margin/VBox/MainMenu"
const STAND_OFFS := [
	Vector2i(0, 5),
	Vector2i(5, 0),
	Vector2i(-5, 0),
	Vector2i(0, -5),
	Vector2i(0, 4),
	Vector2i(4, 0),
	Vector2i(-4, 0),
	Vector2i(0, -4),
]


func run() -> void:
	step("start")
	if not await start_game():
		return
	var it: Interaction = current_scene.get_node(INTERACTION)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	await grant_resources()
	await toggle_mode()
	await click("CanvasLayer1/BuildingsButton")
	it.build.set_tool(BuildPlacement.Tool.GUARD)
	var placer := ConstructionPlacer.new(map)
	var anchor: Variant = _find_anchor(map, placer)
	if anchor == null:
		printerr("build_guard_post: no anchor on this seed")
		done(false)
		return
	if not await _stand_near(it, map, placer, inventory, anchor):
		printerr("build_guard_post: could not reach anchor %s" % anchor)
		done(false)
		return
	var vp := _cell_vp(it, map, anchor)
	it.build.update_preview(vp, vp)
	for _j in 8:
		await process_frame
	if (
		it.build.price != Vector2i(14, 6)
		or not it.build.reasons.is_empty()
		or BuildPreview.firing_range(it) != 80.0
	):
		printerr("build_guard_post: preview refused %s cost %s" % [it.build.reasons, it.build.cost])
		done(false)
		return
	await snapshot("guard-preview")
	step("place")
	it.build.commit()
	for i in 20:
		await physics_frame
	var found := false
	for p in map.placed_structures().values():
		if str(p["name"]) == "guard_post":
			found = true
			break
	if not found or BuildPreview.firing_range(it) != 0.0:
		printerr("build_guard_post: placements %s" % map.placed_structures())
		done(false)
		return
	await snapshot("guard-placed")

	step("save")
	var saved := []
	root.get_node("MapGen").map_saved.connect(func(path: String) -> void: saved.append(path))
	if (
		not await menu_save()
		or not await wait_until(func() -> bool: return not saved.is_empty(), 5.0)
	):
		printerr("build_guard_post: save failed")
		done(false)
		return
	await click(MAIN_MENU_BUTTON)
	await wait_until(menu_root_visible, 10.0)
	var err: String = root.get_node("MapGen").load_map_inputs(saved[0])
	if err != "" or not await start_game():
		printerr("build_guard_post: load %s" % err)
		done(false)
		return
	for i in 20:
		await physics_frame
	map = current_scene.get_node(WORLD_MAP)
	var ok: bool = false
	for p in map.placed_structures().values():
		if str(p["name"]) == "guard_post":
			ok = true
			break
	await snapshot("guard-loaded")
	done(ok)


func _find_anchor(map: TileMap, placer: ConstructionPlacer) -> Variant:
	var base: Vector2i = map.spawn_point + Vector2i(20, 2)
	for r in range(8, 56):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var cell := base + Vector2i(dx, dy)
				if placer.can_place_geometry(BuildCosts.GUARD_POST, [cell], 0).is_empty():
					return cell
	return null


func _stand_near(
	it: Interaction,
	map: TileMap,
	placer: ConstructionPlacer,
	inventory: Inventory,
	anchor: Vector2i
) -> bool:
	var one: Array[Vector2i] = [anchor]
	for off: Vector2i in STAND_OFFS:
		hero().global_position = map.to_global(map.map_to_local(anchor + off))
		for i in 8:
			await process_frame
		if (
			it.in_reach(anchor)
			and (
				placer
				. can_place(BuildCosts.GUARD_POST, one, inventory, it.build.footprint_rotation)
				. is_empty()
			)
		):
			return true
	return false


func _cell_vp(it: Interaction, map: TileMap, cell: Vector2i) -> Vector2:
	return it.get_canvas_transform() * map.to_global(map.map_to_local(cell))
