extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49

const JOIN_CODE := MULTIPLAYER_VIEW + "/AccessCredentials/JoinInviteCode"
const MAIN_KEYBOARD := "CanvasLayer2/MainMenu/LetterKeyboard"
const PLAYERS := MENU_PANEL + "/Panel/Margin/Players"
const USERNAME := PLAYERS + "/Invite/Username"
const EXPIRY := PLAYERS + "/Invite/Expiry"
const ISSUE := PLAYERS + "/Actions/Issue"
const REVOKE := PLAYERS + "/Actions/Revoke"
const CODE := PLAYERS + "/Result/Code"


func run() -> void:
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, START_TIMEOUT_S):
		_fail("invite drive: main menu did not open")
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	if not await _join_field():
		return
	await host_from_menu()
	if not await wait_until(func() -> bool: return hero() != null, START_TIMEOUT_S):
		_fail("invite drive: host did not spawn")
		return
	await _manage_invites()


func _join_field() -> bool:
	step("enter an invite on Join Server")
	await click(MULTIPLAYER_BUTTON)
	var presets := current_scene.get_node(MULTIPLAYER_VIEW + "/BuiltInServers")
	await click(str(current_scene.get_path_to(presets.get_child(1))))
	await _enter_text(JOIN_CODE, "FLAG-ABCD-EFGH-JKLM")
	if not await _close_keyboard(MAIN_KEYBOARD):
		return false
	await click(JOIN_BUTTON)
	var status := current_scene.get_node(MULTIPLAYER_VIEW + "/JoinStatus") as Label
	var field := current_scene.get_node(JOIN_CODE) as LineEdit
	if not status.is_visible_in_tree() or field.text != "FLAG-ABCD-EFGH-JKLM":
		return _fail("invite drive: the code or username prompt was lost after validation")
	var title := current_scene.get_node(MULTIPLAYER_VIEW + "/Title") as Label
	var viewport := root.get_visible_rect()
	if (
		not viewport.encloses(title.get_global_rect())
		or not viewport.encloses(status.get_global_rect())
	):
		return _fail("invite drive: the join title or username prompt was clipped")
	await snapshot("join-invite")
	await click(MULTIPLAYER_VIEW + "/Actions/BackButton")
	return (
		field.text.is_empty() or _fail("invite drive: the code persisted after leaving Join Server")
	)


func _manage_invites() -> void:
	step("create an invite with expiry")
	await click(MENU_BUTTON)
	await click(MENU_PANEL + "/Panel/Margin/VBox/Players")
	await _enter_text(USERNAME, "Lookout")
	if not await _close_keyboard(PLAYERS + "/LetterKeyboard"):
		return
	var expiry := current_scene.get_node(EXPIRY) as OptionButton
	await click(EXPIRY)
	for _index in expiry.item_count:
		if expiry.get_popup().get_focused_item() == expiry.item_count - 1:
			break
		await tap_key(KEY_UP)
	await tap_key(KEY_ENTER)
	if expiry.get_selected_id() != 604800:
		_fail("invite drive: 7 days was not selected")
		return
	await click(ISSUE)
	var code := current_scene.get_node(CODE) as LineEdit
	var list := current_scene.get_node(PLAYERS + "/Players") as ItemList
	var panel := current_scene.get_node(MENU_PANEL + "/Panel") as Control
	if (
		not code.is_visible_in_tree()
		or not code.text.begins_with("FLAG-")
		or not _pending_invite(list)
		or not root.get_visible_rect().encloses(panel.get_global_rect())
	):
		_fail("invite drive: the created invite or its actions did not appear in the panel")
		return
	await snapshot("issued-invite")

	step("copy, re-issue and revoke the invite")
	await click(PLAYERS + "/Result/Copy")
	var first := code.text
	if DisplayServer.clipboard_get() != first:
		_fail("invite drive: the clipboard did not receive the code")
		return
	await click(ISSUE)
	if code.text == first or not code.text.begins_with("FLAG-"):
		_fail("invite drive: re-issue did not replace the first code")
		return
	await click(REVOKE)
	var revoke := current_scene.get_node(REVOKE) as Button
	if code.is_visible_in_tree() or not revoke.disabled:
		_fail("invite drive: the revoked invite is still shown as active")
		return
	await snapshot("revoked-invite")
	done(true)


func _pending_invite(list: ItemList) -> bool:
	for index in list.item_count:
		var text := list.get_item_text(index)
		if text.begins_with("Lookout") and text.contains("Invite pending"):
			return true
	return false


func _close_keyboard(path: String) -> bool:
	var keyboard := current_scene.get_node(path) as Control
	var confirm := keyboard.find_child("OK", true, false) as Control
	if not keyboard.is_visible_in_tree() or confirm == null:
		return _fail("invite drive: no letter keyboard for invite entry")
	await click(str(current_scene.get_path_to(confirm)))
	return true
