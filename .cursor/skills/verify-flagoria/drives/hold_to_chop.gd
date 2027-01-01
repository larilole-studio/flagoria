## fixture
## launch: --seed 49
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const ATTACK_BUTTON := "CanvasLayer1/TouchScreenButton"
const JOYSTICK := "CanvasLayer1/player_joystick"

var impacts: Array[Vector2i] = []


func run() -> void:
	step("host and select chop")
	if not await start_game():
		return
	await toggle_mode()
	var interaction := current_scene.get_node(INTERACTION) as Interaction
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var inventory := current_scene.get_node(INVENTORY) as Inventory
	if interaction.mode != Interaction.Mode.INTERACT:
		done(false)
		return

	var trees := _paint_grove(map)
	interaction.chop_hit.connect(func(cell: Vector2i, _hit: int) -> void: impacts.append(cell))
	var wood := inventory.count_of(&"wood")
	await snapshot("grove")
	done(
		(
			await _keyboard_walk(interaction, map, inventory, trees, wood)
			and await _touch_and_mouse_walk(map, inventory, trees, wood)
		)
	)


func _keyboard_walk(
	interaction: Interaction, map: TileMap, inventory: Inventory, trees: Array[Vector2i], wood: int
) -> bool:
	var start_x := hero().global_position.x

	step("walk with D and Space held")
	_key(KEY_D, true)
	_key(KEY_SPACE, true)
	if not await wait_until(func() -> bool: return impacts.has(trees[0]), 3.0):
		printerr("hold chop: keyboard did not land an impact at %s" % hero().global_position)
		return false
	await snapshot("keyboard-swing")
	if not await wait_until(func() -> bool: return _stump(map, trees[1]), 4.0):
		printerr("hold chop: keyboard did not fell the second tree, impacts %s" % [impacts])
		return false
	if (
		not _stump(map, trees[0])
		or impacts.count(trees[0]) != 3
		or impacts.count(trees[1]) != 3
		or hero().global_position.x - start_x < 170.0
		or impacts.has(trees[7])
		or inventory.count_of(&"wood") != wood + 4
	):
		printerr("hold chop: expected two full chops during one keyboard walk")
		return false
	await snapshot("keyboard-stumps")

	step("release Space during the next chop")
	if not await wait_until(func() -> bool: return impacts.has(trees[2]), 2.0):
		printerr("hold chop: no third impact to interrupt")
		return false
	_key(KEY_SPACE, false)
	var hits_at_release := impacts.size()
	var passed_tree := interaction.cell_center(trees[2]).x + 85.0
	var walked_past := await wait_until(
		func() -> bool: return hero().global_position.x > passed_tree, 2.0
	)
	_key(KEY_D, false)
	await create_timer(0.5).timeout
	if (
		not walked_past
		or interaction.chopping()
		or impacts.size() != hits_at_release
		or not map.has_tree(trees[2])
	):
		printerr("hold chop: expected to walk past the third tree without finishing it")
		return false
	await snapshot("released")
	return true


func _touch_and_mouse_walk(
	map: TileMap, inventory: Inventory, trees: Array[Vector2i], wood: int
) -> bool:
	step("hold touch attack then move with the second finger")
	var attack := current_scene.get_node(ATTACK_BUTTON) as Node2D
	var stick := current_scene.get_node(JOYSTICK) as Node2D
	var button_position: Vector2 = root.get_final_transform() * attack.aim_center()
	var stick_position := to_window(stick, Vector2.RIGHT * 20.0)
	var touch_start_x := hero().global_position.x
	_touch(0, button_position, true)
	_touch(1, stick_position, true)
	if not await wait_until(func() -> bool: return _stump(map, trees[4]), 5.0):
		printerr("hold chop: touch did not fell its second tree, impacts %s" % [impacts])
		return false
	_touch(0, button_position, false)
	_touch(1, stick_position, false)
	if not _stump(map, trees[3]) or hero().global_position.x - touch_start_x < 70.0:
		printerr("hold chop: expected two stumps during one joystick walk")
		return false
	await snapshot("touch-stumps")

	step("walk with a mouse button held")
	var playfield := to_window(hero(), Vector2(0, -30))
	_key(KEY_D, true)
	_mouse(playfield, true)
	var mouse_cut := await wait_until(func() -> bool: return _stump(map, trees[5]), 4.0)
	_mouse(playfield, false)
	_key(KEY_D, false)
	if not mouse_cut or not map.has_tree(trees[6]) or inventory.count_of(&"wood") != wood + 10:
		printerr("hold chop: mouse or final inventory/radius check failed, impacts %s" % [impacts])
		return false
	await snapshot("mouse-stump")
	return true


func _paint_grove(map: TileMap) -> Array[Vector2i]:
	current_scene.get_node("World/TowerCapture").set_physics_process(false)
	map.replace_structures([])
	map.set_process(false)
	var origin := map.local_to_map(map.to_local(hero().global_position))
	for y in range(-9, 10):
		for x in range(-8, 50):
			var cell := origin + Vector2i(x, y)
			map.set_cell(0, cell, TileCatalog.SOURCE_ID, TileCatalog.GRASS_A)
			map.erase_cell(FOLIAGE_LAYER, cell)
			map.erase_cell(GROUND_DECOR_LAYER, cell)
	var trees: Array[Vector2i] = []
	for offset in [
		Vector2i(6, -2),
		Vector2i(14, 1),
		Vector2i(22, -2),
		Vector2i(29, 1),
		Vector2i(35, -2),
		Vector2i(43, 1),
		Vector2i(10, -7),
		Vector2i(7, -2)
	]:
		var cell := origin + Vector2i(offset)
		map.set_cell(FOLIAGE_LAYER, cell, TileCatalog.SOURCE_ID, TileCatalog.TREE)
		trees.append(cell)
	return trees


func _stump(map: TileMap, cell: Vector2i) -> bool:
	return map.get_cell_atlas_coords(GROUND_DECOR_LAYER, cell) == TileCatalog.STUMP


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _touch(index: int, position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	Input.parse_input_event(event)


func _mouse(position: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = position
	event.pressed = pressed
	Input.parse_input_event(event)
