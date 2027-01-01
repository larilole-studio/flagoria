## launch: --seed 42
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const SavedServers = preload("res://Scripts/shell/saved_servers.gd")
const ACTIONS_ROW := MULTIPLAYER_VIEW + "/Actions"
const ADDRESS_FIELD := ACTIONS_ROW + "/AddressEntry"
const BUILT_IN_SERVERS := MULTIPLAYER_VIEW + "/BuiltInServers"
const JOIN_CODE := MULTIPLAYER_VIEW + "/AccessCredentials/JoinInviteCode"
const MAIN_KEYBOARD := "CanvasLayer2/MainMenu/LetterKeyboard"
const CONFIRM := MULTIPLAYER_VIEW + "/Confirm"
const SAVED_LIST := MULTIPLAYER_VIEW + "/SavedScroll/SavedServers"
const SAVED_ADDRESS := "127.0.0.1:9799"
const CUSTOM_ADDRESS := "127.0.0.1:9801"


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(2400, 1080)
	if not await open_multiplayer():
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])

	step("empty-list")
	var list := current_scene.get_node_or_null(SAVED_LIST)
	if list == null or list.get_child_count() != 0:
		_fail("expected an empty saved-server list")
		return
	await snapshot("multiplayer-empty")

	step("blank-join")
	await click(JOIN_BUTTON)
	var status: Label = current_scene.get_node(MULTIPLAYER_VIEW + "/JoinStatus")
	if (
		not status.is_visible_in_tree()
		or status.text != "Enter the host's IP address"
		or not current_scene.multiplayer.multiplayer_peer is OfflineMultiplayerPeer
		or FileAccess.file_exists(SavedServers.PATH)
	):
		_fail("blank Join did not stay offline with the expected prompt")
		return

	if await capture_saved_server(list) and await confirm_delete(list):
		await check_built_in_servers()


func capture_saved_server(list: Node) -> bool:
	step("reopen-with-saved-server")
	var fixture := ConfigFile.new()
	fixture.set_value(SavedServers.SECTION, SavedServers.KEY, PackedStringArray([SAVED_ADDRESS]))
	if fixture.save(SavedServers.PATH) != OK:
		return _fail("could not seed the saved-server fixture")
	await click(ACTIONS_ROW + "/BackButton")
	if not menu_root_visible():
		return _fail("Back did not return to the main menu")
	await click(MULTIPLAYER_BUTTON)
	if list.get_child_count() != 1 or list.get_child(0).text != SAVED_ADDRESS:
		return _fail("saved server was not listed after reopening Multiplayer")
	var field: LineEdit = current_scene.get_node(ADDRESS_FIELD)
	if (
		not field.is_visible_in_tree()
		or not current_scene.get_node(JOIN_BUTTON).is_visible_in_tree()
	):
		return _fail("the filled list hid the address or Join")
	await snapshot("multiplayer-saved")
	return true


func confirm_delete(list: Node) -> bool:
	step("confirm-delete")
	await click(str(current_scene.get_path_to(list.get_child(0))))
	var field: LineEdit = current_scene.get_node(ADDRESS_FIELD)
	if field.text != SAVED_ADDRESS:
		return _fail("tapping a saved server did not fill the address")
	await click(ACTIONS_ROW + "/DeleteButton")
	if not current_scene.get_node(CONFIRM).is_visible_in_tree():
		return _fail("Delete did not ask for confirmation")
	await click(CONFIRM + "/No")
	if list.get_child_count() != 1 or current_scene.get_node(CONFIRM).is_visible_in_tree():
		return _fail("No did not cancel the deletion")
	await click(ACTIONS_ROW + "/DeleteButton")
	await click(CONFIRM + "/Yes")
	if list.get_child_count() != 0:
		return _fail("Yes did not remove the saved server")
	if not await open_multiplayer():
		return false
	return (
		current_scene.get_node(SAVED_LIST).get_child_count() == 0
		or _fail("deleted server reappeared after a scene reload")
	)


func check_built_in_servers() -> void:
	step("check default server choices and type a custom address")
	var presets := current_scene.get_node_or_null(BUILT_IN_SERVERS) as Control
	if presets == null or presets.get_child_count() != 2:
		_fail("expected Public and Friends server choices")
		return
	var public := presets.get_child(0) as Button
	var friends := presets.get_child(1) as Button
	if not presets_visible(public, friends):
		return
	await _enter_text(ADDRESS_FIELD, CUSTOM_ADDRESS)
	var keyboard := current_scene.get_node(MAIN_KEYBOARD) as Control
	var ok := keyboard.find_child("OK", true, false)
	var address := current_scene.get_node(ADDRESS_FIELD) as LineEdit
	if address.text != CUSTOM_ADDRESS or not keyboard.is_visible_in_tree() or ok == null:
		_fail("could not enter the custom server address")
		return
	await click(str(current_scene.get_path_to(ok)))

	var invite := current_scene.get_node(JOIN_CODE) as LineEdit
	var actions := current_scene.get_node(ACTIONS_ROW) as Control
	step("select the Public server")
	await click(str(current_scene.get_path_to(public)))
	if address.text != "play.larilole.com" or invite.is_visible_in_tree():
		_fail("Public did not fill its address and hide the invite field")
		return
	await snapshot("multiplayer-public")

	step("select the Friends server")
	await click(str(current_scene.get_path_to(friends)))
	if (
		address.text != "peters.larilole.com"
		or not invite.is_visible_in_tree()
		or not root.get_visible_rect().encloses(invite.get_global_rect())
		or not root.get_visible_rect().encloses(actions.get_global_rect())
	):
		_fail("Friends did not fill its address and show the invite field in the viewport")
		return
	await snapshot("multiplayer-friends")

	step("reopen Join Server and check the remembered custom address")
	if not await open_multiplayer():
		return
	address = current_scene.get_node(ADDRESS_FIELD) as LineEdit
	if address.text == CUSTOM_ADDRESS:
		done(true)
	else:
		_fail("the last custom address was not restored after a scene reload")


func presets_visible(public: Button, friends: Button) -> bool:
	var viewport := root.get_visible_rect()
	for preset in [public, friends]:
		if not preset.is_visible_in_tree() or not viewport.encloses(preset.get_global_rect()):
			return _fail("a built-in server choice was hidden or clipped")
	return (
		(public.text == "Public" and friends.text == "Friends")
		or _fail("expected Public and Friends server labels")
	)


func open_multiplayer() -> bool:
	if change_scene_to_file(MAIN) != OK:
		return _fail("cannot load " + MAIN)
	if not await wait_until(
		func() -> bool: return current_scene != null and current_scene.has_node(MULTIPLAYER_BUTTON),
		START_TIMEOUT_S
	):
		return _fail("no Multiplayer button")
	await click(MULTIPLAYER_BUTTON)
	return true
