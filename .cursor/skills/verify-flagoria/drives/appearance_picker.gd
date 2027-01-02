## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const JOIN_PICKER := MULTIPLAYER_VIEW + "/AppearancePicker"
const JOIN_NAME := MULTIPLAYER_VIEW + "/JoinName"
const PLAYER_NAME := "Grove"


func run() -> void:
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, 8.0):
		done(false)
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])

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

	step("capture the shared profile in both menus")
	await click(MULTIPLAYER_BUTTON)
	await snapshot("join-server-prefilled")
	await click(MULTIPLAYER_VIEW + "/Actions/BackButton")
	await click(WORLDS_BUTTON)
	await snapshot("singleplayer-prefilled")
	done(true)


func _click_editor(editor: Control, name: String) -> void:
	var control := editor.find_child(name, true, false) as Control
	await click(str(current_scene.get_path_to(control)))
