extends "res://tests/helpers/test_helpers.gd"

const MAIN := preload("res://flagoria_main.tscn")
const WorldMap := preload("res://Scripts/world/TileMap.gd")
const OwnedState := preload("res://Scripts/net/owned_state.gd")
const MAIN_MENU := "CanvasLayer2/MainMenu"
const START_BUTTON := "RootLayout/Controls/PlayerGuideButton"
const PAUSE_MENU := "CanvasLayer1/InGameMenu"
const SIEGE_TIPS := "CanvasLayer1/SiegeTips"
const HELP_BUTTON := "CanvasLayer1/ProductionLevel/Rows/Heading/GuideHelp"
const CASTLE := Vector2i(18, 24)
const SAWMILL := Vector2i(25, 24)
const DORMANT_HOME := Vector2i(37, 28)
const PERIMETER_EDGE := Vector2i(37, 40)


func _test_player_guide() -> int:
	var scene := await mount_ui_scene(MAIN, root.size, 2)
	var failures := await check_offline_guide(scene)
	failures += await check_pause_guide(scene)
	await free_ui_scene(scene)
	failures += await check_contextual_help()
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


func check_contextual_help() -> int:
	var previous_size := root.size
	root.size = Vector2i(960, 540)
	var save_path := (
		"user://siege-tips-test-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	)
	var scene := await mount_guide_match(save_path)
	var failures := await check_building_links(scene)
	failures += await check_first_siege_tips(scene)
	await free_ui_scene(scene)

	scene = await mount_guide_match(save_path)
	var map := scene.get_node("World/worldMap") as WorldMap
	var actor := scene.get_node("World/1") as Node2D
	actor.position = map.map_to_local(PERIMETER_EDGE)
	if not attack_home(scene):
		printerr("FAIL siege tips: could not reopen siege in the restarted match")
		failures += 1
	await process_frame
	await process_frame
	if scene.get_node(SIEGE_TIPS).is_visible_in_tree():
		printerr("FAIL siege tips: seen tips repeated after reloading from disk")
		failures += 1
	await free_ui_scene(scene)
	DirAccess.remove_absolute(save_path)
	root.size = previous_size
	return failures


func mount_guide_match(save_path: String) -> Node:
	var scene := MAIN.instantiate()
	scene.get_node(SIEGE_TIPS).save_path = save_path
	root.add_child(scene)
	scene.get_node(MAIN_MENU).enter_match()
	var map := scene.get_node("World/worldMap") as WorldMap
	generate_seeded_chunk(map, 11, 0.0)
	(
		map
		. replace_structures(
			[
				["castle", 1, CASTLE, 0, 1, true],
				["sawmill", 1, SAWMILL, 0, 2],
				["castle", OwnedState.FIRST_DORMANT_OWNER, DORMANT_HOME, 0, 3, true],
			]
		)
	)
	var actor := add_combat_actor(scene, map.map_to_local(Vector2i(21, 26)))
	actor.set_physics_process(false)
	await process_frame
	await process_frame
	return scene


func check_building_links(scene: Node) -> int:
	var map := scene.get_node("World/worldMap") as WorldMap
	var actor := scene.get_node("World/1") as Node2D
	var camera := actor.get_node("Camera2D") as Camera2D
	var menu := scene.get_node(PAUSE_MENU)
	var help := scene.get_node_or_null(HELP_BUTTON) as Button
	if help == null:
		printerr("FAIL player guide: building panel is missing its help action")
		return 1
	var failures := 0
	for anchor in [CASTLE, SAWMILL]:
		actor.position = map.map_to_local(anchor + Vector2i(0, 2))
		actor.reset_physics_interpolation()
		camera.reset_smoothing()
		camera.force_update_scroll()
		await process_frame
		await process_frame
		await guide_touch(map, map.map_to_local(anchor))
		if not help.is_visible_in_tree():
			printerr("FAIL player guide: building tap did not show help at ", anchor)
			return failures + 1
		await guide_touch(help, help.size / 2.0)
		var guide := menu.get_node_or_null("PlayerGuide") as Control
		if guide == null or not guide.is_visible_in_tree():
			printerr("FAIL player guide: help tap did not open guide at ", anchor)
			return failures + 1
		if anchor == CASTLE:
			failures += check_siege_article(guide)
		elif find_visible_guide_control(guide, "GuidePage_sieges") == null:
			printerr("FAIL player guide: sawmill help did not fall back to the index")
			failures += 1
		failures += await close_contextual_guide(menu, guide)
		if not help.is_visible_in_tree():
			printerr("FAIL player guide: help tap changed the inspected building")
			failures += 1
	return failures


func check_first_siege_tips(scene: Node) -> int:
	var menu := scene.get_node(PAUSE_MENU)
	var tips := scene.get_node(SIEGE_TIPS) as Control
	var map := scene.get_node("World/worldMap") as WorldMap
	var actor := scene.get_node("World/1") as Node2D
	var message := tips.find_child("TipMessage", true, false) as Label
	actor.position = map.map_to_local(PERIMETER_EDGE + Vector2i.DOWN)
	await process_frame
	await process_frame
	var failures := 0
	if tips.is_visible_in_tree():
		printerr("FAIL siege tips: unexpected tip outside the perimeter: ", message.text)
		failures += 1
	actor.position = map.map_to_local(PERIMETER_EDGE)
	if not await wait_until(tips.is_visible_in_tree, 500):
		printerr("FAIL siege tips: entering the protected perimeter showed no tip")
		return failures + 1
	await process_frame
	if message.text != "Offline home protected":
		printerr("FAIL siege tips: entering the perimeter showed ", message.text)
		failures += 1
	var tip_guide := tips.find_child("TipGuide", true, false) as Button
	await guide_touch(tip_guide, tip_guide.size / 2.0)
	var guide := menu.get_node_or_null("PlayerGuide") as Control
	if guide == null or not guide.is_visible_in_tree():
		printerr("FAIL siege tips: tip link did not open the guide")
		return failures + 1
	failures += check_siege_article(guide)
	failures += await close_contextual_guide(menu, guide)

	if not attack_home(scene) or not await wait_until(tips.is_visible_in_tree, 500):
		printerr("FAIL siege tips: attacking the player's home castle showed no tip")
		return failures + 1
	await process_frame
	if message.text != "Your home castle is under siege":
		printerr("FAIL siege tips: the first attack showed ", message.text)
		failures += 1
	var dismiss := tips.find_child("TipDismiss", true, false) as Button
	await guide_touch(dismiss, dismiss.size / 2.0)
	if tips.is_visible_in_tree() or menu.is_open():
		printerr("FAIL siege tips: dismiss did not return to gameplay")
		failures += 1
	return failures


func attack_home(scene: Node) -> bool:
	var map := scene.get_node("World/worldMap") as WorldMap
	var health := scene.get_node("World/BuildingHealth") as BuildingHealth
	return health.host_damage(map.structure_placement_at(CASTLE).get("id", 0), 1, 2)


func close_contextual_guide(menu: Control, guide: Control) -> int:
	var close_button := guide.find_child("GuideClose", true, false) as Button
	await guide_touch(close_button, close_button.size / 2.0)
	if menu.is_open() or not menu.menu_button.is_visible_in_tree():
		printerr("FAIL player guide: contextual close left the player in a menu")
		return 1
	return 0


func guide_touch(item: CanvasItem, local_point: Vector2) -> void:
	var window_point := (
		root.get_final_transform() * (item.get_global_transform_with_canvas() * local_point)
	)
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.pressed = pressed
		touch.position = window_point
		Input.parse_input_event(touch)
		Input.flush_buffered_events()
		await process_frame
	await process_frame
