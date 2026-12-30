## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const JOIN_PICKER := MULTIPLAYER_VIEW + "/AppearancePicker"
const HOST_PICKER := WORLDS_VIEW + "/Header/AppearancePicker"
const JOIN_NAME := MULTIPLAYER_VIEW + "/JoinName"
const HOST_NAME := WORLDS_VIEW + "/Header/HostName"
const ADDRESS := MULTIPLAYER_VIEW + "/Actions/AddressEntry"
const WORLD_BACK := WORLDS_VIEW + "/Body/Actions/Back"
const PLAYER_NAME := "Grove"
const APPEARANCE := {"color": "gold", "emblem": "custom:0000081070408"}
const RESTART := "--check-restarted-profile"


func run() -> void:
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, 8.0):
		done(false)
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	if RESTART in OS.get_cmdline_user_args():
		done(await _check_restarted_profile())
		return

	step("edit the profile in Join Server")
	await click(MULTIPLAYER_BUTTON)
	await _enter_text(JOIN_NAME, PLAYER_NAME)
	await click(JOIN_PICKER + "/Appearance")
	var editor := current_scene.get_node("CanvasLayer2/JoinAppearanceEditor")
	await _click_editor(editor, "ColorGold")
	await _click_editor(editor, "EmblemCustom")
	for index in [3, 10, 16, 17, 18, 24, 31]:
		await _click_editor(editor, "Pixel%d" % index)
	await snapshot("custom-emblem")
	await _click_editor(editor, "Done")
	await click(MULTIPLAYER_VIEW + "/Actions/BackButton")

	step("restart the app with its saved user data")
	var args := ["--path", ProjectSettings.globalize_path("res://")]
	args.append_array(
		(
			["--headless"]
			if DisplayServer.get_name() == "headless"
			else ["--rendering-driver", "opengl3"]
		)
	)
	args.append_array(["--script", get_script().resource_path, "--", RESTART])
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid <= 0:
		done(false)
		return
	var exited := await wait_until(func() -> bool: return not OS.is_process_running(pid), 75.0)
	if not exited:
		OS.kill(pid)
	done(exited and OS.get_process_exit_code(pid) == 0)


func _check_restarted_profile() -> bool:
	step("inspect the prefilled menus after restart")
	await click(SELF_HOST_BUTTON)
	if not _prefilled(HOST_NAME, HOST_PICKER):
		return false
	await snapshot("self-host-prefilled")
	await click(WORLD_BACK)
	await click(MULTIPLAYER_BUTTON)
	if not _prefilled(JOIN_NAME, JOIN_PICKER):
		return false
	await snapshot("join-server-prefilled")
	await click(MULTIPLAYER_VIEW + "/Actions/BackButton")
	await click(WORLDS_BUTTON)
	if not _prefilled(HOST_NAME, HOST_PICKER):
		return false
	await snapshot("singleplayer-prefilled")

	step("start a singleplayer world with the profile")
	await click(NEW_WORLD_BUTTON)
	if not await wait_until(func() -> bool: return hero() != null and _has_profile(1), 15.0):
		printerr("singleplayer did not use the saved profile")
		return false
	await click(MENU_BUTTON)
	await click(MENU_PANEL + "/Panel/Margin/VBox/MainMenu")
	if not await wait_until(menu_root_visible, 8.0):
		return false
	return await _join_dedicated()


func _join_dedicated() -> bool:
	step("join a dedicated server with the profile")
	var socket := UDPServer.new()
	if socket.listen(0, "127.0.0.1") != OK:
		return false
	var port := socket.get_local_port()
	socket.stop()
	var log := ProjectSettings.globalize_path("user://profile-server.log")
	var pid := (
		OS
		. create_process(
			OS.get_executable_path(),
			[
				"--headless",
				"--path",
				ProjectSettings.globalize_path("res://"),
				"--log-file",
				log,
				"--",
				"--server",
				"--port=%d" % port,
			]
		)
	)
	if pid <= 0:
		return false
	var listening := await wait_until(
		func() -> bool: return "Dedicated server listening" in FileAccess.get_file_as_string(log),
		20.0
	)
	var joined := false
	if listening:
		await click(MULTIPLAYER_BUTTON)
		if await _type_address("127.0.0.1:%d" % port):
			await click(JOIN_BUTTON)
			joined = await wait_until(
				func() -> bool:
					return (
						hero() != null and _has_profile(current_scene.multiplayer.get_unique_id())
					),
				20.0
			)
	if OS.is_process_running(pid):
		OS.kill(pid)
	if not joined:
		printerr("dedicated join did not receive the saved profile")
	return joined


func _type_address(address: String) -> bool:
	await click(ADDRESS)
	var keyboard := current_scene.get_node("CanvasLayer2/MainMenu/LetterKeyboard") as Control
	if not await wait_until(keyboard.is_visible_in_tree, 2.0):
		return false
	for index in address.length():
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = address.unicode_at(index)
		root.push_input(key)
		await process_frame
	var confirm := keyboard.find_child("OK", true, false)
	await click(str(current_scene.get_path_to(confirm)))
	return current_scene.get_node(ADDRESS).text == address


func _prefilled(field_path: String, picker_path: String) -> bool:
	var field := current_scene.get_node(field_path) as LineEdit
	var picker := current_scene.get_node(picker_path) as Control
	var matches: bool = (
		field.is_visible_in_tree()
		and field.text == PLAYER_NAME
		and picker.choice() == APPEARANCE
		and root.get_visible_rect().encloses(picker.get_global_rect())
	)
	if not matches:
		printerr("profile not prefilled in %s: %s %s" % [field_path, field.text, picker.choice()])
	return matches


func _has_profile(peer_id: int) -> bool:
	var sessions := current_scene.get_node("PlayerSessions")
	return (
		sessions.name_for(peer_id) == PLAYER_NAME and sessions.appearance_for(peer_id) == APPEARANCE
	)


func _click_editor(editor: Control, name: String) -> void:
	var control := editor.find_child(name, true, false) as Control
	await click(str(current_scene.get_path_to(control)))
