extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const GRASS := [TileCatalog.GRASS_A, TileCatalog.GRASS_B, TileCatalog.GRASS_C, TileCatalog.GRASS_D]
const MAIN_MENU_BUTTON := MENU_PANEL + "/Panel/Margin/VBox/MainMenu"
const SAVED_WORLDS := WORLDS_VIEW + "/Body/ListInset/Scroll/List"
const LOAD := WORLDS_VIEW + "/Body/Actions/Load"


func run() -> void:
	if not await start_game():
		return
	await grant_resources()
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var player := hero() as CharacterBody2D
	var feet := player.get_node("CollisionShape2D") as CollisionShape2D
	var from := map.local_to_map(map.to_local(feet.global_position))
	var barracks := StructurePlacer.load_named("barracks")
	var site := _find_site(map, barracks, from)
	if site.is_empty():
		_fail("barracks: no reachable grass plot")
		return
	step("walk to the grass plot")
	for cell: Vector2i in site.route:
		if not await WalkCells.walk(self, map, player, cell):
			done(false)
			return

	var anchor: Vector2i = site.anchor
	var footprint := StructurePlacer.footprint(barracks, anchor)
	var before := {}
	for cell: Vector2i in footprint:
		before[cell] = map.get_cell_atlas_coords(0, cell)
		if before[cell] not in GRASS:
			_fail("barracks: grass not drawn at %s" % cell)
			return
	await snapshot("barracks-grass-before")

	step("place barracks using the build picker")
	if interaction.mode != Interaction.Mode.INTERACT:
		await toggle_mode()
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.BARRACKS)
	var center := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	if interaction.build.has_pointer_origin():
		origin = interaction.build.cost_cell
	var start := root.get_final_transform() * (center + Vector2(0, 64))
	var delta := to_window(map, map.map_to_local(anchor)) - to_window(map, map.map_to_local(origin))
	await BuildDrag.drag_touch(
		self, start, start + delta, func() -> void: await snapshot("barracks-preview")
	)
	if not _check_placement(map, anchor, footprint, before):
		done(false)
		return
	await snapshot("barracks-placed")

	step("save and reload from Worlds")
	if not await _reload():
		_fail("barracks: save or reload failed")
		return
	map = current_scene.get_node(WORLD_MAP)
	if not _check_placement(map, anchor, footprint, before):
		done(false)
		return
	await snapshot("barracks-loaded")
	done(true)


func _find_site(map: TileMap, barracks: Structure, from: Vector2i) -> Dictionary:
	for radius in range(1, 41):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var anchor := from + Vector2i(x, y)
				var cells := StructurePlacer.footprint(barracks, anchor).keys()
				if not cells.all(
					func(cell: Vector2i) -> bool: return map.predict_cell(cell)[0] in GRASS
				):
					continue
				if not map.can_place_structure(barracks, anchor).is_empty():
					continue
				var stand := anchor + Vector2i(0, 2)
				var route := WalkCells.route(map, from, stand, get_multiplayer().get_unique_id())
				if not route.is_empty():
					return {"anchor": anchor, "route": route.slice(1)}
	return {}


func _check_placement(
	map: TileMap, anchor: Vector2i, footprint: Dictionary, before: Dictionary
) -> bool:
	var placement: Dictionary = map.structure_placement_at(anchor)
	var owner := get_multiplayer().get_unique_id()
	if placement.get("name") != "barracks" or placement.get("owner") != owner:
		printerr("barracks: placement missing at ", anchor)
		return false
	if placement["cells"] != footprint.keys():
		printerr("barracks: occupied cells changed at ", anchor)
		return false
	for cell: Vector2i in footprint:
		var object: Dictionary = footprint[cell][1]
		var is_exit: bool = "hero_exit" in object.get("attributes", [])
		if map.is_hero_exit(cell, owner) != is_exit:
			printerr("barracks: entry behavior changed at ", cell)
			return false
		if map.get_cell_atlas_coords(0, cell) != before[cell]:
			printerr("barracks: placed ground changed at ", cell)
			return false
	return true


func _reload() -> bool:
	var saved := []
	root.get_node("MapGen").map_saved.connect(func(path: String) -> void: saved.append(path))
	if (
		not await menu_save()
		or not await wait_until(func() -> bool: return not saved.is_empty(), 5.0)
	):
		return false
	await click(MAIN_MENU_BUTTON)
	if not await wait_until(menu_root_visible, 10.0):
		return false
	await click(WORLDS_BUTTON)
	var list: ItemList = current_scene.get_node(SAVED_WORLDS)
	if (
		list.item_count != 1
		or not await wait_until(func() -> bool: return list.get_item_rect(0).has_area(), 5.0)
	):
		return false
	var at := to_window(list, list.get_item_rect(0).get_center())
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
		await process_frame
	await click(LOAD)
	return await wait_until(func() -> bool: return hero() != null, START_TIMEOUT_S)
