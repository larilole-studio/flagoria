extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49

const SELF_HOST := MENU_ROOT + "/SelfHostButton"
const READY := "CanvasLayer2/WorldsPanel/Margin/Hosting"
const WORLD_ACTIONS := WORLDS_VIEW + "/Body/Actions"
const LIST := WORLDS_VIEW + "/Body/ListInset/Scroll/List"
const MAP := "CanvasLayer2/MapAdminPanel/Margin/VBox"
const PAUSE := MENU_PANEL + "/Panel/Margin/VBox"
const JoinAddress = preload("res://Scripts/net/join_address.gd")


func run() -> void:
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, START_TIMEOUT_S):
		_fail("main menu did not open")
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	if not await check_back() or not await host_new():
		return
	if not await host_saved():
		return
	await tap_key(KEY_ESCAPE)
	if not await wait_until(menu_root_visible, START_TIMEOUT_S):
		_fail("Back did not stop hosting and return to the root")
		return
	done(true)


func check_back() -> bool:
	step("self-host-back")
	await click(SELF_HOST)
	await tap_key(KEY_ESCAPE)
	if not menu_root_visible():
		return _fail("Escape did not return to the root")
	await click(SELF_HOST)
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if not menu_root_visible():
		return _fail("Android Back did not return to the root")
	return true


func host_new() -> bool:
	step("new-world-from-map-settings")
	await click(SELF_HOST)
	await _enter_text(WORLDS_VIEW + "/Header/HostName", "Grove")
	await click(WORLDS_VIEW + "/Header/AppearancePicker/Appearance")
	var editor := current_scene.get_node("CanvasLayer2/WorldAppearanceEditor")
	var color := editor.find_child("ColorGold", true, false)
	await click(str(current_scene.get_path_to(color)))
	var done_button := editor.find_child("Done", true, false)
	await click(str(current_scene.get_path_to(done_button)))
	await click(MAP_SETTINGS_BUTTON)
	await click(MAP + "/ButtonsDefaults/Back")
	await click(MAP_SETTINGS_BUTTON)
	await click(MAP + "/Buttons2/Start")
	if not await check_hosting():
		return false
	await click(READY + "/Actions/Continue")
	if not await menu_save():
		return _fail("could not save the hosted world")
	var address: Label = current_scene.get_node(PAUSE + "/HostAddress")
	if (
		not address.is_visible_in_tree()
		or not address.text.contains(":%d" % current_scene.host_port)
	):
		return _fail("match menu did not keep the host address")
	await click(PAUSE + "/MainMenu")
	if not await wait_until(menu_root_visible, START_TIMEOUT_S):
		return _fail("could not return to the root after saving")
	return true


func host_saved() -> bool:
	step("host-a-saved-world")
	await click(WORLDS_BUTTON)
	var list: ItemList = current_scene.get_node(LIST)
	if list.item_count != 1:
		return _fail("the Worlds picker did not list the save")
	var saved: String = list.get_item_metadata(0)
	await click(WORLD_ACTIONS + "/Back")
	await click(SELF_HOST)
	if list.item_count != 1 or list.get_item_metadata(0) != saved:
		return _fail("Self-Host listed a different save")
	await snapshot("self-host-saved-worlds")
	if not await select_save(list):
		return _fail("could not select the saved world")
	await click(WORLD_ACTIONS + "/Load")
	if not await check_hosting():
		return false
	if current_scene.save_name != saved:
		return _fail("hosting started a different world")
	await snapshot("self-host-address")
	return true


func check_hosting() -> bool:
	if not await wait_until(func() -> bool: return hero() != null, START_TIMEOUT_S):
		return _fail("hosting did not spawn the local player")
	var address: Label = current_scene.get_node(READY + "/Endpoints")
	if not address.is_visible_in_tree() or address.text.is_empty():
		return _fail("active Self-Host did not show an address")
	for endpoint in address.text.split(", "):
		var parsed := JoinAddress.parse(endpoint)
		if not parsed["ok"] or parsed["port"] != current_scene.host_port:
			return _fail("active endpoint cannot be entered in Join Server")
	var sessions := current_scene.get_node("PlayerSessions")
	if sessions.name_for(1) != "Grove" or sessions.appearance_for(1)["color"] != "gold":
		return _fail("hosting did not keep the host profile")
	return true


func select_save(list: ItemList) -> bool:
	if not await wait_until(func() -> bool: return list.get_item_rect(0).size.y > 1, 2.0):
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
	return list.get_selected_items().has(0)
