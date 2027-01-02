## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const WALL_ACTION := "CanvasLayer1/WallAction"
const POPUP := "CanvasLayer1/WallUpgrade"
const RUN_LENGTH := 9

var _map: TileMap
var _interaction: Interaction


func run() -> void:
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	_interaction = current_scene.get_node(INTERACTION)
	await grant_resources("AddWood")
	await hold("ui_down", 12)
	var cells := await _find_site()
	if cells.is_empty() or not await _place_run(cells):
		_fail("could not place a reachable wooden wall run")
		return

	step("double-tap once in each group to make three gates")
	for index in [1, 4, 7]:
		var cell := cells[index]
		await tap_cell(cell)
		await _touch_at(to_window(_map, _map.map_to_local(cell)), true)
		if not _map.wall_state(cell).get("gate", false):
			_fail("the double-tap did not create a gate at %s" % cell)
			return

	step("inspect the wooden gate with insufficient funds")
	var popup := current_scene.get_node(POPUP) as WorldTooltip
	var button := popup.get_node("Rows/Upgrade") as Button
	if not await _prove_first_purchase(cells, button, popup):
		return

	for tier in [[3, 6, "Stone"], [7, 11, "Ironbound"]]:
		step("upgrade the connected run to %s" % tier[2])
		for level in range(tier[0], tier[1] + 1):
			if not await _upgrade_run(cells, level, button):
				return
		await snapshot("whole-run-" + tier[2].to_lower())
	await tap_cell(cells[7])
	if button.disabled or not Bounds.check(self, popup, 2):
		_fail("the Ironbound gate should show the next run upgrade")
		return
	await snapshot("ironbound-upgrade")
	done(true)


func _prove_first_purchase(cells: Array[Vector2i], button: Button, popup: WorldTooltip) -> bool:
	await tap_cell(cells[4])
	if not button.disabled or not Bounds.check(self, popup, 2):
		_fail("the gate upgrade should be visible and disabled with zero stone")
		return false
	await snapshot("gate-shortage")

	await grant_resources()

	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var before := BuildCosts.balance(inventory)
	step("buy one upgrade for all nine wall segments")
	if not await _upgrade_run(cells, 2, button):
		return false
	if BuildCosts.balance(inventory) != before - Vector2i(18, 27):
		_fail("the nine-segment run did not cost 18 wood and 27 stone")
		return false
	await tap_cell(cells[4])
	if button.text != "Upgrade 9 segments" or not Bounds.check(self, popup, 2):
		_fail("the gate did not show the full run's next upgrade")
		return false
	await snapshot("whole-run-level-two")
	return true


func _upgrade_run(cells: Array[Vector2i], level: int, button: Button) -> bool:
	await tap_cell(cells[4])
	if not button.is_visible_in_tree() or button.disabled:
		return _fail("run upgrade to level %d unavailable" % level)
	await _touch_at(to_window(button, button.size / 2.0))
	for cell in cells:
		if _map.wall_state(cell).get("level") != level:
			return _fail("run upgrade to level %d did not apply at %s" % [level, cell])
	if not _map.wall_state(cells[4]).get("gate", false):
		return _fail("the upgraded gate did not survive")
	return true


func _place_run(cells: Array[Vector2i]) -> bool:
	step("place and extend a wooden wall with the Wall tool")
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.WALL)
	var origin := to_window(_map, _map.map_to_local(_interaction.build.cost_cell))
	var starter := to_window(_map, _map.map_to_local(cells[0]))
	var end := to_window(_map, _map.map_to_local(cells.back()))
	await BuildDrag.drag_touch(self, origin, starter)
	await click(WALL_ACTION)
	if not _map.has_wall(cells[0]):
		return false
	await click(WALL_ACTION)
	var from := to_window(hero(), Vector2(0, -50))
	await BuildDrag.drag_touch(self, from, from + end - starter)
	await tap_key(KEY_1)
	return cells.all(func(cell: Vector2i) -> bool: return _map.has_wall(cell))


func _touch_at(position: Vector2, double_tap := false) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = position
		event.pressed = pressed
		event.double_tap = pressed and double_tap
		Input.parse_input_event(event)
		await process_frame
		await process_frame


func _find_site() -> Array[Vector2i]:
	var here := Walk.cell_at(_map, hero())
	var placer := ConstructionPlacer.new(_map)
	for radius in range(9):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var stand := here + Vector2i(dx, dy)
				if stand != here and not _map.predicted_clear(stand):
					continue
				var cells: Array[Vector2i] = []
				for x in RUN_LENGTH:
					cells.append(stand + Vector2i(x - 4, -2))
				if not placer.can_place_geometry(BuildCosts.WALL_BLOCK, cells).is_empty():
					continue
				if Walk.route(_map, here, stand, 1).is_empty():
					continue
				if await Walk.follow(self, _map, hero(), stand):
					return cells
	return []
