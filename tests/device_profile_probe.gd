extends SceneTree

const WaitBudget = preload("res://tests/helpers/wait_budget.gd")
const PlayerProfile = preload("res://Scripts/shell/player_profile.gd")

const MAIN := "res://flagoria_main.tscn"
const MENU := "CanvasLayer2/MainMenu/"
const ROOT_BUTTONS := MENU + "RootLayout/Controls/"
const JOIN := MENU + "MultiplayerPanel/VBoxContainer/"
const WORLDS := "CanvasLayer2/WorldsPanel/Margin/VBox/"
const LEGACY_FIXTURE := "res://tests/fixtures/legacy_player_profile.json"
const LEGACY_NAME := "Alder"
const LEGACY_APPEARANCE := {"color": "teal", "emblem": "crown"}
const EDITED_NAME := "Grove"
const EDITED_APPEARANCE := {"color": "gold", "emblem": "custom:0000000000008"}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var writing := args[1] == "write"
	if writing:
		var path := MapSave.path_for("legacy-profile")
		DirAccess.make_dir_recursive_absolute(MapSave.SAVE_DIR)
		if DirAccess.copy_absolute(LEGACY_FIXTURE, path) != OK:
			printerr("Could not install legacy profile fixture")
			quit(1)
			return
	var ok := await _open_menu()
	if ok:
		ok = await _import_and_edit() if writing else await _check_restart(int(args[2]))
	quit(0 if ok else 1)


func _import_and_edit() -> bool:
	_press(ROOT_BUTTONS + "WorldsButton")
	if not _load_legacy() or not _check_player(1, LEGACY_NAME, LEGACY_APPEARANCE):
		return false
	var imported := PlayerProfile.new()
	if imported.username != LEGACY_NAME or imported.appearance != LEGACY_APPEARANCE:
		printerr("Legacy profile was not persisted: ", imported.username, " ", imported.appearance)
		return false
	if not await _open_menu():
		return false
	_press(ROOT_BUTTONS + "MultiplayerButton")
	var username := current_scene.get_node(JOIN + "JoinName") as LineEdit
	username.text = EDITED_NAME
	username.text_changed.emit(username.text)
	_press(JOIN + "AppearancePicker/Appearance")
	var editor := current_scene.get_node("CanvasLayer2/JoinAppearanceEditor")
	for entry in ["ColorGold", "EmblemCustom"]:
		(editor.find_child(entry, true, false) as Button).pressed.emit()
	(editor.find_child("Pixel3", true, false) as Button).button_pressed = true
	(editor.find_child("Done", true, false) as Button).pressed.emit()
	return true


func _check_restart(port: int) -> bool:
	_press(ROOT_BUTTONS + "MultiplayerButton")
	if not _check_menu(JOIN + "JoinName", JOIN + "AppearancePicker"):
		return false
	_press(JOIN + "Actions/BackButton")
	_press(ROOT_BUTTONS + "WorldsButton")
	if not _check_menu(WORLDS + "Header/PlayerName", WORLDS + "Header/AppearancePicker"):
		return false
	if not _load_legacy() or not _check_player(1, EDITED_NAME, EDITED_APPEARANCE):
		return false
	if not await _open_menu():
		return false
	_press(ROOT_BUTTONS + "MultiplayerButton")
	var address := current_scene.get_node(JOIN + "Actions/AddressEntry") as LineEdit
	address.text = "127.0.0.1:%d" % port
	_press(JOIN + "Actions/JoinButton")
	var joined := await WaitBudget.new(15000).wait_for(
		func() -> bool:
			var api := current_scene.multiplayer
			var peer := api.multiplayer_peer
			if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
				return false
			var peer_id := api.get_unique_id()
			return peer_id > 1 and current_scene.has_node("World/%d" % peer_id),
		process_frame
	)
	if not joined:
		printerr("Dedicated server did not admit the profile client")
		return false
	return _check_player(current_scene.multiplayer.get_unique_id(), EDITED_NAME, EDITED_APPEARANCE)


func _open_menu() -> bool:
	# Let deferred layout from the previous world finish before removing it.
	if current_scene != null:
		await process_frame
	if change_scene_to_file(MAIN) != OK:
		printerr("Could not open the main menu")
		return false
	await scene_changed
	await process_frame
	return true


func _press(path: String) -> void:
	(current_scene.get_node(path) as Button).pressed.emit()


func _load_legacy() -> bool:
	var list := current_scene.get_node(WORLDS + "Body/ListInset/Scroll/List") as ItemList
	for index in list.item_count:
		if list.get_item_metadata(index) == "legacy-profile":
			list.select(index)
			_press(WORLDS + "Body/Actions/Load")
			return true
	printerr("Legacy profile world is missing from Singleplayer")
	return false


func _check_menu(field: String, picker: String) -> bool:
	var name_field := current_scene.get_node(field) as LineEdit
	var found: Dictionary = current_scene.get_node(picker).choice()
	if (
		name_field.is_visible_in_tree()
		and name_field.text == EDITED_NAME
		and found == EDITED_APPEARANCE
	):
		return true
	printerr("Profile mismatch in ", field, ": ", name_field.text, " ", found)
	return false


func _check_player(peer_id: int, expected_name: String, expected_appearance: Dictionary) -> bool:
	var sessions := current_scene.get_node("PlayerSessions")
	var name: String = sessions.name_for(peer_id)
	var appearance: Dictionary = sessions.appearance_for(peer_id)
	if (
		current_scene.has_node("World/%d" % peer_id)
		and name == expected_name
		and appearance == expected_appearance
	):
		return true
	printerr("Profile mismatch for peer ", peer_id, ": ", name, " ", appearance)
	return false
