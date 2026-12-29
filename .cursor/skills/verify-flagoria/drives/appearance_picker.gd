## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const JOIN_PICKER := MULTIPLAYER_VIEW + "/AppearancePicker"
const HOST_PICKER := WORLDS_VIEW + "/Header/AppearancePicker"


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
	await click(MULTIPLAYER_VIEW + "/Actions/BackButton")
	step("draw a custom emblem in Worlds and host")
	await click(SELF_HOST_BUTTON)
	await click(HOST_PICKER + "/Appearance")
	var host_editor := current_scene.get_node("CanvasLayer2/WorldAppearanceEditor")
	await _click_editor(host_editor, "ColorGold")
	await _click_editor(host_editor, "EmblemCustom")
	for index in [3, 10, 16, 17, 18, 24, 31]:
		await _click_editor(host_editor, "Pixel%d" % index)
	await snapshot("host-custom-emblem")
	await _click_editor(host_editor, "Done")
	await click(NEW_WORLD_BUTTON)
	await click(HOSTING_CONTINUE)
	var sessions := current_scene.get_node("PlayerSessions")
	var expected := {"color": "gold", "emblem": "custom:0000081070408"}
	var ready := func() -> bool: return hero() != null and sessions.appearance_for(1) == expected
	done(await wait_until(ready, 10.0))


func _click_editor(editor: Control, name: String) -> void:
	var control := editor.find_child(name, true, false) as Control
	await click(str(current_scene.get_path_to(control)))
