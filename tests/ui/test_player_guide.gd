extends "res://tests/helpers/test_helpers.gd"

const MAIN := preload("res://flagoria_main.tscn")
const MAIN_MENU := "CanvasLayer2/MainMenu"
const START_BUTTON := "RootLayout/Controls/PlayerGuideButton"
const PAUSE_MENU := "CanvasLayer1/InGameMenu"


func _test_player_guide() -> int:
	var scene := await mount_ui_scene(MAIN, root.size, 2)
	var failures := await check_offline_guide(scene)
	failures += await check_pause_guide(scene)
	await free_ui_scene(scene)
	return failures


func check_offline_guide(scene: Node) -> int:
	var menu := scene.get_node(MAIN_MENU)
	var entry: Button = menu.get_node(START_BUTTON)
	entry.pressed.emit()
	var guide := menu.get_node_or_null("PlayerGuide")
	if guide == null or not guide.is_visible_in_tree() or entry.is_visible_in_tree():
		printerr("FAIL player guide: menu did not open the offline guide")
		return 1

	var failures := 0
	var search: LineEdit = guide.find_child("GuideSearch", true, false)
	set_guide_query(search, "sIeGeS")
	if find_visible_guide_control(guide, "GuidePage_sieges") == null:
		printerr("FAIL player guide: case-insensitive title search missed Sieges")
		failures += 1
	set_guide_query(search, "dIsCoNnEcT")
	var result := find_visible_guide_control(guide, "GuidePage_sieges") as Button
	if result == null:
		printerr("FAIL player guide: case-insensitive body search missed Sieges")
		failures += 1
	else:
		result.pressed.emit()
		failures += check_siege_article(guide)
		root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	set_guide_query(search, "no such guide page")
	if (
		find_visible_guide_control(guide, "GuideEmpty") == null
		or find_visible_guide_control(guide, "GuidePage_sieges") != null
	):
		printerr("FAIL player guide: no-match state is missing")
		failures += 1
	set_guide_query(search, "")
	if (
		find_visible_guide_control(guide, "GuideEmpty") != null
		or find_visible_guide_control(guide, "GuidePage_sieges") == null
	):
		printerr("FAIL player guide: clearing search did not restore the page index")
		failures += 1
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	if not entry.is_visible_in_tree() or not entry.has_focus():
		printerr("FAIL player guide: Android back did not restore main menu focus")
		failures += 1
	return failures


func check_pause_guide(scene: Node) -> int:
	scene.get_node(MAIN_MENU).enter_match()
	var menu := scene.get_node(PAUSE_MENU)
	menu.open()
	menu.status_label.text = "Saved: 2026-01-01 12:00"
	menu.player_guide_button.pressed.emit()
	var guide := menu.get_node_or_null("PlayerGuide")
	if (
		guide == null
		or not guide.is_visible_in_tree()
		or not menu.is_open()
		or menu.resume_button.is_visible_in_tree()
	):
		printerr("FAIL player guide: opening from Pause did not retain the open menu")
		return 1
	var close_button: Button = guide.find_child("GuideClose", true, false)
	close_button.pressed.emit()
	await process_frame
	if (
		not menu.is_open()
		or not menu.player_guide_button.has_focus()
		or not menu.save_button.is_visible_in_tree()
		or menu.status_label.text != "Saved: 2026-01-01 12:00"
	):
		printerr("FAIL player guide: closing did not restore the previous Pause state")
		return 1
	menu.open_player_guide(&"sieges")
	var failures := check_siege_article(menu.get_node("PlayerGuide"))
	return failures


func check_siege_article(guide: Node) -> int:
	var title := find_visible_guide_control(guide, "GuideArticleTitle") as Label
	var body := find_visible_guide_control(guide, "GuideArticleBody") as Label
	if title == null or title.text != "Sieges" or body == null:
		printerr("FAIL player guide: Sieges did not open")
		return 1
	for value in ["30-minute", "12 tiles", "12 damage", "1 HP"]:
		if not body.text.contains(value):
			printerr("FAIL player guide: Siege article is missing ", value)
			return 1
	return 0


func set_guide_query(search: LineEdit, query: String) -> void:
	search.text = query
	search.text_changed.emit(query)


func find_visible_guide_control(guide: Node, control_name: String) -> Control:
	var control := guide.find_child(control_name, true, false) as Control
	return control if control != null and control.is_visible_in_tree() else null
