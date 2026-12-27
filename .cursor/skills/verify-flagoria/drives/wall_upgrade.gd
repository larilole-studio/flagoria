## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const BUILDINGS := "CanvasLayer1/BuildingsButton"
const WALL_ACTION := "CanvasLayer1/WallAction"
const POPUP := "CanvasLayer1/WallUpgrade"
const UPGRADE := POPUP + "/Rows/Upgrade"
const DIRECTIONS := [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	await grant_resources("AddWood")
	await hold("ui_down", 12)
	var cell := _wall_site(map, interaction)
	if cell == Vector2i.MAX:
		_fail("no reachable wall site near spawn")
		return
	if not await _place_wood_wall(map, interaction, cell):
		return

	step("double-tap to make a wooden gate")
	await tap_cell(cell)
	await _touch_at(to_window(map, map.map_to_local(cell)), true)
	var gate: Dictionary = map.wall_state(cell)
	if not gate.get("gate", false) or map.wall_hp(cell) != 14:
		_fail("the double-tap did not create an intact wooden gate")
		return
	var wood_atlas := map.get_cell_atlas_coords(FOLIAGE_LAYER, cell)
	await snapshot("wood-gate")

	step("select the gate and show the upgrade price with insufficient funds")
	await tap_cell(cell)
	var popup := current_scene.get_node_or_null(POPUP) as WorldTooltip
	var button := current_scene.get_node_or_null(UPGRADE) as Button
	if popup == null or button == null or not button.disabled or not Bounds.check(self, popup, 1):
		_fail("the gate upgrade should be visible and disabled with zero stone")
		return
	await snapshot("not-enough-stone")

	step("buy the stone upgrade for four stone")
	await grant_resources()
	var stone := inventory.count_of(Inventory.STONE)
	await tap_cell(cell)
	if button.disabled or not Bounds.check(self, popup, 1):
		_fail("the funded gate upgrade should be available")
		return
	await snapshot("gate-upgrade")
	await _touch_at(to_window(button, button.size / 2.0))
	if (
		map.wall_state(cell).get("family") != WallSolver.STONE
		or not map.wall_state(cell).get("gate", false)
		or map.wall_state(cell).get("owner") != gate.get("owner")
		or map.get_cell_atlas_coords(FOLIAGE_LAYER, cell) == wood_atlas
		or map.wall_hp(cell) != 28
		or inventory.count_of(Inventory.STONE) != stone - 4
	):
		_fail("the upgrade did not convert the gate in place and spend four stone")
	else:
		await snapshot("stone-gate")
		done(true)


func _place_wood_wall(map: TileMap, interaction: Interaction, cell: Vector2i) -> bool:
	step("open Buildings and place a wooden Wall")
	await click(BUILDINGS)
	var radial: RadialMenu = current_scene.get_node(BuildPlacement.RADIAL_PATH)
	if not radial.visible or radial.option_count() != 8:
		return _fail("Buildings should show seven wedges and Demolish")
	await _tap_radial(radial, BuildToolRow.picker_tools().find(BuildPlacement.Tool.WALL), 1)
	await snapshot("wall-menu")
	await _choose_building(BuildPlacement.Tool.WALL, 1)
	if interaction.build.tool != BuildPlacement.Tool.WALL:
		await _choose_building(BuildPlacement.Tool.WALL, 1)
	var origin := to_window(map, map.map_to_local(interaction.build.cost_cell))
	var target := to_window(map, map.map_to_local(cell))
	await BuildDrag.drag_touch(self, origin, target)
	await click(WALL_ACTION)
	if map.wall_hp(cell) != 14 or map.wall_state(cell).get("family") != WallSolver.PALISADE:
		return _fail("could not place the wooden wall")
	await tap_key(KEY_1)
	if interaction.mode != Interaction.Mode.COMBAT:
		return _fail("the sword shortcut did not return to normal play")
	await snapshot("wood-wall")
	return true


func _touch_at(position: Vector2, double_tap := false) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = position
		event.pressed = pressed
		event.double_tap = pressed and double_tap
		Input.parse_input_event(event)
		await process_frame
		await process_frame


func _wall_site(map: TileMap, interaction: Interaction) -> Vector2i:
	var placer := ConstructionPlacer.new(map)
	var origin := map.local_to_map(map.to_local(hero().global_position))
	for direction: Vector2i in DIRECTIONS:
		for distance in [1, 2]:
			var target: Vector2i = origin + direction * distance
			var offset := interaction.cell_center(target) - hero().global_position
			if offset.length() < 14 or offset.length() > 26:
				continue
			if placer.can_place_geometry(BuildCosts.WALL_BLOCK, [target]).is_empty():
				return target
	return Vector2i.MAX
