## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const JOIN_PICKER := MULTIPLAYER_VIEW + "/AppearancePicker"


func run() -> void:
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, 8.0):
		done(false)
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	step("open the Multiplayer appearance preview")
	await click(MULTIPLAYER_BUTTON)
	await click(JOIN_PICKER + "/Appearance")
	var join_editor := current_scene.get_node("CanvasLayer2/JoinAppearanceEditor")
	await _click_editor(join_editor, "EmblemDiamond")
	var join_picker := current_scene.get_node(JOIN_PICKER)
	if join_picker.choice() != {"color": "red", "emblem": "diamond"}:
		printerr("join appearance did not select diamond: ", join_picker.choice())
		done(false)
		return
	await snapshot("join-appearance")
	await _click_editor(join_editor, "Done")
	step("draw a custom emblem")
	await click(JOIN_PICKER + "/Appearance")
	await _click_editor(join_editor, "ColorGold")
	await _click_editor(join_editor, "EmblemCustom")
	for index in [3, 10, 16, 17, 18, 24, 31]:
		await _click_editor(join_editor, "Pixel%d" % index)
	await snapshot("join-custom-emblem")
	await _click_editor(join_editor, "Done")
	done(join_picker.choice() == {"color": "gold", "emblem": "custom:0000081070408"})


func _click_editor(editor: Control, name: String) -> void:
	var control := editor.find_child(name, true, false) as Control
	await click(str(current_scene.get_path_to(control)))
