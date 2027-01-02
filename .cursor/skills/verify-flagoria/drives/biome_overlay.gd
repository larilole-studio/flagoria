## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const PHONE_SIZE := Vector2i(960, 540)
const MENU_ROWS := MENU_PANEL + "/Panel/Margin/VBox"
const SETTINGS := MENU_PANEL + "/Panel/Margin/Settings"
const HUD := "CanvasLayer1/"


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = PHONE_SIZE
	var port := int(OS.get_environment("FLAGORIA_COORDINATES_CLIENT_PORT"))
	var started := await _join_from_menu(port) if port > 0 else await start_game()
	if not started:
		return
	if port > 0 and get_multiplayer().is_server():
		_fail("expected a multiplayer client")
		return
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var overlay := current_scene.get_node(HUD + "BiomeOverlay") as Label
	if not await _keyboard_toggle(overlay, _player_cell(map)):
		return

	step("enable Show coordinates from touch Settings")
	await _tap_control(MENU_BUTTON)
	await _tap_control(MENU_ROWS + "/Settings")
	await _tap_control(SETTINGS + "/ShowCoordinates")
	var checkbox := current_scene.get_node(SETTINGS + "/ShowCoordinates") as CheckButton
	if not checkbox.is_visible_in_tree() or not checkbox.button_pressed:
		_fail("touch did not enable the Settings checkbox")
		return
	await snapshot("coordinates-settings")
	await _tap_control(SETTINGS + "/Back")
	await _tap_control(MENU_ROWS + "/Resume")
	var first := _player_cell(map)
	if not _shows_cell(overlay, first) or not _clear_of_hud(overlay):
		_fail("the local coordinates are missing or overlap the HUD")
		return
	await snapshot("biome-overlay-open")

	step("walk with the touch stick and watch the local coordinates change")
	var stick := current_scene.get_node(HUD + "player_joystick") as Node2D
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		if not map.predicted_clear(first + direction):
			continue
		var point := to_window(stick, Vector2(direction) * 20.0)
		_touch(point, true)
		var moved := await wait_until(func() -> bool: return _player_cell(map) != first, 1.0)
		_touch(point, false)
		if moved:
			break
	if not await wait_until(
		func() -> bool:
			return _player_cell(map) != first and _shows_cell(overlay, _player_cell(map)),
		2.0
	):
		_fail("the overlay did not follow the local player")
		return
	await snapshot("biome-overlay-walking")
	done(true)


func _keyboard_toggle(overlay: Label, cell: Vector2i) -> bool:
	step("toggle the overlay with F3")
	if overlay.visible:
		return _fail("the overlay should start hidden")
	await tap_key(KEY_F3)
	if not _shows_cell(overlay, cell):
		return _fail("F3 did not show the local tile")
	await tap_key(KEY_F3)
	return not overlay.visible or _fail("F3 did not hide the overlay")


func _tap_control(path: String) -> void:
	var control := current_scene.get_node(path) as Control
	for pressed in [true, false]:
		_touch(to_window(control, control.size / 2.0), pressed)
		await process_frame
		await process_frame


func _touch(point: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = pressed
	Input.parse_input_event(touch)


func _clear_of_hud(overlay: Label) -> bool:
	var rect := overlay.get_global_rect()
	if not root.get_visible_rect().grow(-4.0).encloses(rect):
		return false
	for path in ["StatusPlate", "MapButton", "RunButton", "InGameMenu/MenuButton"]:
		var control := current_scene.get_node(HUD + path) as Control
		if control.is_visible_in_tree() and rect.intersects(control.get_global_rect()):
			return false
	return true


func _player_cell(map: TileMap) -> Vector2i:
	return map.local_to_map(map.to_local(hero().global_position))


func _shows_cell(overlay: Label, cell: Vector2i) -> bool:
	return overlay.visible and "Tile %d, %d" % [cell.x, cell.y] in overlay.text
