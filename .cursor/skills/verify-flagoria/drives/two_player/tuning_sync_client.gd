extends "res://.cursor/skills/verify-flagoria/drives/two_player/tuning_sync_host.gd"

const KEYBOARD := "CanvasLayer2/MainMenu/LetterKeyboard"


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = WINDOW_SIZE
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, START_TIMEOUT_S):
		_fail("main menu did not open")
		return

	step("join the host using the Multiplayer menu")
	await click(MULTIPLAYER_BUTTON)
	await click(MULTIPLAYER_VIEW + "/Actions/AddressEntry")
	var keyboard := current_scene.get_node(KEYBOARD)
	var keys := ["l", "o", "c", "a", "l", "h", "o", "s", "t", "Colon"]
	for digit in str(DRIVE_PORT):
		keys.append("Digit" + digit)
	keys.append("OK")
	for key in keys:
		await click(str(current_scene.get_path_to(keyboard.find_child(key, true, false))))
	await click(JOIN_BUTTON)
	if not await wait_until(
		func() -> bool: return hero() != null and current_scene.world_params != null,
		START_TIMEOUT_S
	):
		_fail("joiner did not enter the world")
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])

	step("check that the non-admin has no Tuning or resource grant controls")
	await _touch(MENU_BUTTON)
	var tuning: Control = current_scene.get_node(TUNING_BUTTON)
	var resources: Control = current_scene.get_node(MENU_ROWS + "/ResourceGrants")
	if tuning.is_visible_in_tree() or resources.is_visible_in_tree():
		_fail("the non-admin can see admin controls")
		return
	await snapshot("joiner-admin-controls-hidden")

	step("show a castle build preview using the host's cost")
	await _touch(MENU_ROWS + "/Resume")
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.CASTLE)
	if not await _show_preview(
		BuildCosts.CASTLE, Vector2i(40, 15), "castle-build-preview", ["", "ui_down", "ui_down"]
	):
		await snapshot("preview-diagnostic")
		_fail("no reachable castle preview showing 40 wood and 15 stone")
		return

	step("leave through the in-game menu")
	await _touch(MENU_BUTTON)
	await _touch(MENU_ROWS + "/MainMenu")
	done(await wait_until(menu_root_visible, 5))
