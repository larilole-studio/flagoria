## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const BUILDINGS := "CanvasLayer1/BuildingsButton"
const WALL_ACTION := "CanvasLayer1/WallAction"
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
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.WALL)
	var origin := to_window(map, map.map_to_local(interaction.build.cost_cell))
	var target := to_window(map, map.map_to_local(cell))
	await BuildDrag.drag_touch(self, origin, target)
	await click(WALL_ACTION)
	if map.wall_hp(cell) != 6:
		_fail("could not place the wood wall")
		return
	await snapshot("wood-wall")

	step("show the price and refuse when the builder has no stone")
	await click(BUILDINGS)
	var radial: RadialMenu = current_scene.get_node(BuildPlacement.RADIAL_PATH)
	await _tap_radial(radial, BuildToolRow.picker_tools().find(BuildPlacement.Tool.WALL_UPGRADE), 1)
	await snapshot("stone-wall-price")
	await _choose_building(BuildPlacement.Tool.WALL_UPGRADE, 1)
	# Encoding the screenshot can take longer than the picker double-tap window.
	if interaction.build.tool != BuildPlacement.Tool.WALL_UPGRADE:
		await _choose_building(BuildPlacement.Tool.WALL_UPGRADE, 1)
	await tap_cell(cell)
	if interaction.build.reasons != [BuildCosts.NOT_ENOUGH_STONE] or map.wall_hp(cell) != 6:
		_fail("the underfunded upgrade was not refused")
		return
	await snapshot("not-enough-stone")

	step("buy the stone upgrade for four stone")
	await grant_resources()
	var stone := inventory.count_of(Inventory.STONE)
	await tap_cell(cell)
	if (
		map.wall_state(cell).get("family") != WallSolver.STONE
		or map.wall_hp(cell) != 9
		or inventory.count_of(Inventory.STONE) != stone - 4
	):
		_fail("the upgrade did not convert and charge the wall")
		return
	await snapshot("stone-wall")

	step("strike three times and check that stone still stands")
	await toggle_mode()
	var at := to_window(map, map.map_to_local(cell))
	for remaining in [8, 7, 6]:
		for pressed in [true, false]:
			var aim := InputEventMouseButton.new()
			aim.button_index = MOUSE_BUTTON_LEFT
			aim.pressed = pressed
			aim.position = at
			aim.global_position = at
			Input.parse_input_event(aim)
			await process_frame
		if not await wait_until(
			func() -> bool: return map.wall_hp(cell) == remaining and not hero().isAttacking, 3.0
		):
			_fail(
				"stone wall has %d HP after a swing, expected %d" % [map.wall_hp(cell), remaining]
			)
			return
	await snapshot("stone-after-three-sword-hits")
	done(true)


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
