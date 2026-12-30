extends "res://tests/helpers/test_helpers.gd"

const MAIN := preload("res://flagoria_main.tscn")
const MENU := "CanvasLayer2/MainMenu"
const TOP := MENU + "/RootLayout/Controls"
const WORLDS := "CanvasLayer2/WorldsPanel/Margin/VBox"
const MAP_SETTINGS := "CanvasLayer2/MapAdminPanel"
const MULTIPLAYER := MENU + "/MultiplayerPanel/VBoxContainer"
const SETTINGS := MENU + "/SettingsPanel/SettingsLayout"
const EDITOR := "CanvasLayer1/InGameMenu/HudLayoutEdit"
const GAMEPLAY_ROWS := [
	"MobRateRow",
	"TowerRangeRow",
	"TowerDamageRow",
	"TowerCooldownRow",
	"RaidsRow",
	"RaidIntervalRow",
	"RaidGroupRow",
	"RaidRadiusRow",
]


func _test_main_menu_landscape_layout() -> int:
	print("-- test_main_menu_landscape_layout")
	var original_size := root.size
	var version_key := "application/config/version"
	var commit_key := "application/config/build_commit"
	var original_version: String = ProjectSettings.get_setting(version_key)
	var original_commit: String = ProjectSettings.get_setting(commit_key)
	ProjectSettings.set_setting(version_key, "v1.4.0-test.49")
	ProjectSettings.set_setting(commit_key, "0123abcd")
	var fail := 0
	for size in [Vector2i(2400, 1080), Vector2i(480, 270)]:
		var scene := await mount_ui_scene(MAIN, size, 5)
		fail += await check_menu_navigation(scene)
		await free_ui_scene(scene)
	var portrait := await mount_ui_scene(MAIN, Vector2i(540, 960), 5)
	fail += check_root_layout(portrait.get_node(TOP))
	await free_ui_scene(portrait)
	root.size = original_size
	ProjectSettings.set_setting(version_key, original_version)
	ProjectSettings.set_setting(commit_key, original_commit)
	if fail == 0:
		print("PASS test_main_menu_landscape_layout")
	return fail


func check_menu_navigation(scene: Node) -> int:
	var top: Control = scene.get_node(TOP)
	var fail := check_root_layout(top)

	fail += await check_worlds_navigation(scene, top)
	if not top.is_visible_in_tree():
		return fail

	await click_menu_button(top.get_node("MultiplayerButton"))
	var multiplayer: Control = scene.get_node(MULTIPLAYER)
	if (
		top.is_visible_in_tree()
		or not multiplayer.get_node("Actions/AddressEntry").is_visible_in_tree()
		or not multiplayer.get_node("Actions/JoinButton").is_visible_in_tree()
	):
		printerr("FAIL main_menu_landscape_layout: Join Server did not show the address and Join")
		return fail + 1
	if multiplayer.get_node("Title").text != "Join Server":
		printerr("FAIL main_menu_landscape_layout: expected the Join Server screen title")
		fail += 1
	fail += check_menu_bounds(multiplayer) + check_menu_bounds(multiplayer.get_node("Actions"))
	await click_menu_button(multiplayer.get_node("Actions/BackButton"))
	if multiplayer.is_visible_in_tree() or not top.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: Join Server Back did not return to the root")
		return fail + 1

	fail += await check_settings_navigation(scene, top)
	if not top.is_visible_in_tree():
		return fail
	return fail + await check_root_back(scene, top)


func check_root_back(scene: Node, top: Control) -> int:
	for entry in [
		["WorldsButton", WORLDS],
		["MultiplayerButton", MULTIPLAYER],
		["SelfHostButton", WORLDS],
		["SettingsButton", SETTINGS],
	]:
		var button: Button = top.get_node(entry[0])
		var panel: Control = scene.get_node(entry[1])
		for android in [false, true]:
			await click_menu_button(button)
			if not panel.is_visible_in_tree() or top.is_visible_in_tree():
				printerr("FAIL main menu: %s did not open its screen" % button.text)
				return 1
			if android:
				root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			else:
				for pressed in [true, false]:
					var escape := InputEventKey.new()
					escape.keycode = KEY_ESCAPE
					escape.pressed = pressed
					root.push_input(escape, true)
			await process_frame
			if panel.is_visible_in_tree() or not top.is_visible_in_tree() or not button.has_focus():
				printerr("FAIL main menu: Back did not return focus to %s" % button.text)
				return 1
	return 0


func check_settings_navigation(scene: Node, top: Control) -> int:
	var fail := 0
	await click_menu_button(top.get_node("SettingsButton"))
	var settings: Control = scene.get_node(SETTINGS)
	if (
		top.is_visible_in_tree()
		or not settings.is_visible_in_tree()
		or settings.find_child("MapSettingsButton", true, false) != null
	):
		printerr("FAIL main_menu_landscape_layout: unexpected Settings view")
		return fail + 1
	fail += check_menu_bounds(settings)
	var scroll: ScrollContainer = settings.get_node("Scroll")
	var rows: VBoxContainer = scroll.get_node("SettingsRows")
	for child_name in ["MusicVolumeRow", "SFXVolumeRow", "CustomizeHud"]:
		var child := rows.get_node_or_null(child_name) as Control
		if child == null or not scroll.get_global_rect().encloses(child.get_global_rect()):
			printerr("FAIL main_menu_landscape_layout: Settings does not show %s" % child_name)
			return fail + 1
	for row in GAMEPLAY_ROWS:
		if settings.find_child(row, true, false) != null:
			printerr("FAIL main_menu_landscape_layout: %s is still in Settings" % row)
			fail += 1
	await click_menu_button(rows.get_node("CustomizeHud"))
	var editor: Control = scene.get_node(EDITOR)
	if not editor.is_visible_in_tree() or settings.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: HUD preview did not open")
		return fail + 1
	for frame in 5:
		await process_frame
	if not editor.bar_fits_viewport():
		printerr("FAIL main_menu_landscape_layout: HUD toolbar exceeded the viewport")
		return fail + 1
	await click_menu_button(editor.get_node("TopBar/Margin/Row/Done"))
	if editor.is_visible_in_tree() or not settings.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: HUD Done did not return to Settings")
		return fail + 1
	await click_menu_button(settings.get_node("BackButton"))
	if settings.is_visible_in_tree() or not top.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: Settings Back did not return to the root")
		fail += 1
	return fail + check_root_layout(top)


func check_worlds_navigation(scene: Node, top: Control) -> int:
	var fail := 0
	await click_menu_button(top.get_node("WorldsButton"))
	var worlds: Control = scene.get_node_or_null(WORLDS)
	if worlds == null or not worlds.is_visible_in_tree() or top.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: Worlds did not open")
		return fail + 1
	var actions: VBoxContainer = worlds.get_node("Body/Actions")
	var map_button: Button = actions.get_node("MapSettingsButton")
	if actions.has_node("HostButton") or not map_button.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: unexpected Singleplayer actions")
		fail += 1
	var list_column: Control = worlds.get_node("Body/ListInset")
	if list_column.size.x <= actions.size.x:
		printerr("FAIL main_menu_landscape_layout: Worlds list is not the widest column")
		fail += 1
	if list_column.get_global_rect().size.y < actions.get_global_rect().size.y * 0.8:
		printerr("FAIL main_menu_landscape_layout: Worlds list column is shorter than the actions")
		fail += 1
	fail += check_menu_bounds(worlds) + check_menu_bounds(actions)
	fail += await check_gameplay_settings(worlds, actions.get_node("GameplaySettingsButton"))
	var admin: Control = scene.get_node(MAP_SETTINGS)
	await click_menu_button(map_button)
	if top.is_visible_in_tree() or worlds.is_visible_in_tree() or not admin.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: Map Settings did not replace Worlds")
		return fail + 1
	if admin.get_node("Margin/VBox/Buttons2/Start").is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: Singleplayer Map Settings offers hosting")
		fail += 1
	await click_menu_button(admin.get_node("Margin/VBox/ButtonsDefaults/Back"))
	if admin.is_visible_in_tree() or top.is_visible_in_tree() or not worlds.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: Map Settings Back did not return to Worlds")
		return fail + 1
	await click_menu_button(worlds.get_node("Body/Actions/Back"))
	if worlds.is_visible_in_tree() or not top.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: Worlds Back did not return to the root")
		return fail + 1
	return fail


func check_gameplay_settings(worlds: Control, button: Button) -> int:
	var fail := 0
	var gameplay: Control = worlds.get_parent().get_node("GameplaySettings")
	if gameplay.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: Worlds shows Gameplay Settings inline")
		fail += 1
	await click_menu_button(button)
	if not gameplay.is_visible_in_tree() or worlds.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: Gameplay Settings did not replace Worlds")
		return fail + 1
	var scroll: ScrollContainer = gameplay.get_node("GameplayScroll")
	for row in GAMEPLAY_ROWS:
		if not scroll.get_node("Rows/" + row).is_visible_in_tree():
			printerr("FAIL main_menu_landscape_layout: Gameplay Settings is missing %s" % row)
			fail += 1
	fail += check_menu_bounds(gameplay)
	await click_menu_button(gameplay.get_node("Back"))
	if gameplay.is_visible_in_tree() or not worlds.is_visible_in_tree():
		printerr("FAIL main_menu_landscape_layout: Gameplay Settings Back did not return to Worlds")
		return fail + 1
	return fail


func check_root_layout(top: Control) -> int:
	var buttons: Array[Button] = []
	var labels: Array[String] = []
	for child in top.get_children():
		if child is Button:
			buttons.append(child)
			labels.append(child.text)
	if labels != ["Singleplayer", "Join Server", "Self-Host", "Settings"]:
		printerr("FAIL main menu: unexpected root buttons %s" % [labels])
		return 1

	var frame := top.get_viewport_rect().grow(-8)
	var version: Label = top.get_node("Version")
	var chrome := [top.get_node("Banner"), top.get_node("Footer"), version]
	for control: Control in chrome + buttons:
		if not frame.encloses(control.get_global_rect()):
			printerr("FAIL main menu: %s exceeds screen margins" % control.name)
			return 1
		if (
			frame.size.y > frame.size.x
			and control is Button
			and control.get_global_rect().size.y < 40
		):
			printerr("FAIL main menu: %s is too short for portrait touch input" % control.name)
			return 1

	var previous_bottom: float = chrome[0].get_global_rect().end.y
	for button in buttons:
		var bounds := button.get_global_rect()
		if bounds.position.y < previous_bottom:
			printerr("FAIL main menu: %s overlaps the item above it" % button.text)
			return 1
		previous_bottom = bounds.end.y
	if previous_bottom > chrome[1].get_global_rect().position.y:
		printerr("FAIL main menu: the root buttons overlap the footer")
		return 1
	var version_ok := (
		version.is_visible_in_tree() and version.text == "Build: v1.4.0-test.49 (0123abcd)"
	)
	if not version_ok:
		printerr("FAIL main menu: wrong exported build label: ", version.text)
	return int(not version_ok)


func check_menu_bounds(top: Control) -> int:
	var fail := 0
	var viewport := top.get_viewport_rect()
	for control: Control in top.get_children():
		if control.is_visible_in_tree() and not viewport.encloses(control.get_global_rect()):
			printerr(
				(
					"FAIL main_menu_landscape_layout: %s %s outside %s"
					% [control.name, control.get_global_rect(), viewport]
				)
			)
			fail += 1
	return fail


func click_menu_button(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = at
		click.global_position = at
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		root.push_input(click, true)
		await process_frame
	await process_frame
