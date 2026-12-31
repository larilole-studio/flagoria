extends SceneTree
## Leaves a dedicated fixture, then verifies Singleplayer across a scene reload.
## Run by tests/ui/test_ingame_menu.gd.

const WaitBudget = preload("res://tests/helpers/wait_budget.gd")
const VERSION_SETTING := "application/config/version"
const COMMIT_SETTING := "application/config/build_commit"
const RELEASE_BUILD := "Build: v1.4.0-test.49 (0123abcd)"
const PAUSE_ROWS := "Pause/Panel/Margin/VBox"

var _errors := _ErrorLog.new()
var _fail := 0
var _label_usec := 0


class _ErrorLog:
	extends Logger
	## Godot may log from any thread.
	var lines: Array[String] = []
	var _lock := Mutex.new()

	func _log_error(
		function: String,
		_file: String,
		_line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		_error_type: int,
		_script_backtraces: Array[ScriptBacktrace]
	) -> void:
		_lock.lock()
		lines.append("%s: %s" % [function, rationale if rationale != "" else code])
		_lock.unlock()

	func snapshot() -> Array[String]:
		_lock.lock()
		var copy := lines.duplicate()
		_lock.unlock()
		return copy


func _initialize() -> void:
	OS.add_logger(_errors)
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	if not ok:
		printerr("ingame_menu_probe: FAIL %s" % what)
		_fail += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check_build_labels(menu: Control, expected_build: String, expected_server := "") -> void:
	var started := Time.get_ticks_usec()
	var build: Label = menu.get_node(PAUSE_ROWS + "/Version")
	var server: Label = menu.get_node(PAUSE_ROWS + "/ServerVersion")
	var shown_server := server.text if server.is_visible_in_tree() else ""
	_check(
		build.is_visible_in_tree() and build.text == expected_build,
		(
			"expected visible '%s', got '%s' (visible=%s)"
			% [expected_build, build.text, build.is_visible_in_tree()]
		)
	)
	_check(
		shown_server == expected_server and server.is_visible_in_tree() == (expected_server != ""),
		(
			"for '%s', expected server row '%s', got '%s'"
			% [expected_build, expected_server, shown_server]
		)
	)
	_label_usec += Time.get_ticks_usec() - started


func _join_and_leave(port: int) -> bool:
	var joined := current_scene
	var main_menu := joined.get_node("CanvasLayer2/MainMenu")
	main_menu.get_node("RootLayout/Controls/MultiplayerButton").pressed.emit()
	main_menu.address_entry.text = "127.0.0.1:%d" % port
	main_menu.get_node("MultiplayerPanel/VBoxContainer/Actions/JoinButton").pressed.emit()
	var hud := joined.get_node("CanvasLayer1") as CanvasLayer
	if not await WaitBudget.new(10000).wait_for(func() -> bool: return hud.visible, process_frame):
		_check(false, "dedicated fixture did not finish joining")
		return false
	var menu = hud.get_node("InGameMenu")
	menu.menu_button.pressed.emit()
	_check_build_labels(menu, RELEASE_BUILD, "Server: v1.4.0-test.49 (89abcdef)")
	var joined_id := joined.get_instance_id()
	menu.main_menu_button.pressed.emit()
	var disconnected := await WaitBudget.new(5000).wait_for(
		func() -> bool:
			return (
				not is_instance_id_valid(joined_id)
				and current_scene != null
				and current_scene.multiplayer.multiplayer_peer is OfflineMultiplayerPeer
			),
		process_frame
	)
	_check(disconnected, "leaving the dedicated fixture did not return to the offline main menu")
	return disconnected


func _start_world(label: String) -> Node:
	## Start a world from the Singleplayer picker.
	var main = current_scene
	main.get_node("CanvasLayer2/MainMenu/RootLayout/Controls/WorldsButton").pressed.emit()
	main.get_node("CanvasLayer2/WorldsPanel/Margin/VBox/Body/Actions/NewWorld").pressed.emit()
	await _frames(5)
	var me = main.get_node_or_null("World/1")
	_check(me != null, "%s: Singleplayer did not spawn a player" % label)
	_check(
		main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer,
		"%s: Singleplayer opened a network listener" % label
	)
	_check(
		main.get_node("CanvasLayer1/InGameMenu").is_visible_in_tree(),
		"%s: in-game menu not shown" % label
	)
	return main


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_int():
		printerr("ingame_menu_probe: expected the dedicated fixture UDP port")
		quit(1)
		return
	ProjectSettings.set_setting(VERSION_SETTING, "v1.4.0-test.49")
	ProjectSettings.set_setting(COMMIT_SETTING, "0123abcd")
	if change_scene_to_file("res://flagoria_main.tscn") != OK:
		printerr("ingame_menu_probe: could not open the main scene")
		quit(1)
		return
	await _frames(3)
	_check(
		not current_scene.get_node("CanvasLayer1/InGameMenu").is_visible_in_tree(),
		"menu button shown on the main menu"
	)
	var started := Time.get_ticks_usec()
	if not await _join_and_leave(int(args[0])):
		quit(1)
		return
	var join_usec := Time.get_ticks_usec() - started - _label_usec
	var audio = root.get_node("AudioSettings")
	audio.save_path = "user://test_ingame_menu_volume.cfg"
	var game := root.get_node("GameSettings")
	game.save_path = "user://test_ingame_menu_aim.cfg"
	var first: Node = await _start_world("first game")
	audio.set_volume("Music", 0.7)
	var menu = first.get_node("CanvasLayer1/InGameMenu")
	menu.menu_button.pressed.emit()
	_check(menu.is_open(), "Menu button did not open the panel")
	_check_build_labels(menu, RELEASE_BUILD)
	_check(
		menu.save_button.is_visible_in_tree() and menu.save_button.text == "Save",
		"Singleplayer should show Save"
	)
	var slider := menu.find_child("MusicVolume") as HSlider
	_check(slider != null and not slider.is_visible_in_tree(), "Pause has an inline Music slider")
	menu.get_node("Pause/Panel/Margin/VBox/Settings").pressed.emit()
	_check(
		slider != null and slider.is_visible_in_tree(),
		"Music volume slider missing from Pause Settings"
	)
	if slider != null:
		_check(is_equal_approx(slider.value, 0.7), "slider did not show the saved Music volume")
		slider.value = 0.5
		_check(
			is_equal_approx(audio.get_volume("Music"), 0.5), "slider did not update AudioSettings"
		)
		var bus := AudioServer.get_bus_index("Music")
		_check(
			(
				is_equal_approx(AudioServer.get_bus_volume_db(bus), -6.0206)
				and not AudioServer.is_bus_mute(bus)
			),
			"slider did not update the Music bus immediately"
		)
		audio.reset_to_defaults()
		audio.load_from_disk()
		_check(
			is_equal_approx(audio.get_volume("Music"), 0.5),
			"Music volume did not survive settings reload"
		)
	var aim_slider := menu.bomb_aim_slider as HSlider
	_check(
		aim_slider.is_visible_in_tree() and aim_slider.value == 1.0, "missing default aim slider"
	)
	aim_slider.value = 1.4
	_check(is_equal_approx(game.bomb_aim_sensitivity, 1.4), "aim slider did not apply live")
	game.set_bomb_aim_sensitivity(1.0, false)
	game.load_from_disk()
	_check(is_equal_approx(game.bomb_aim_sensitivity, 1.4), "aim sensitivity did not reload")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(menu.main_menu_button.is_visible_in_tree(), "Back did not return to Pause")
	ProjectSettings.set_setting(VERSION_SETTING, "dev")
	ProjectSettings.set_setting(COMMIT_SETTING, "")
	OS.set_environment("FLAGORIA_BUILD_COMMIT", "fedcba98")
	menu.main_menu_button.pressed.emit()
	await _frames(5)

	var again := current_scene
	_check(not is_instance_valid(first), "the old game scene was not freed")
	_check(again != null and again != first, "Main menu did not reload the main scene")
	if again == null or again == first:
		quit(1)
		return
	_check(again.get_node("CanvasLayer2/MainMenu").visible, "main menu not visible after leaving")
	_check(not again.get_node("CanvasLayer1").visible, "HUD still visible after leaving")
	_check(
		again.multiplayer.multiplayer_peer is OfflineMultiplayerPeer,
		"a network peer is left after leaving: %s" % again.multiplayer.multiplayer_peer
	)
	var players := 0
	for child in again.get_node("World").get_children():
		players += 1 if child is CharacterBody2D else 0
	_check(players == 0, "%d players left in the world after leaving" % players)
	var music = root.get_node("MusicPlayer")
	_check(
		music.current_track() == music.MENU_TRACK,
		"menu music not playing after leaving: %s" % music.current_track()
	)

	var second: Node = await _start_world("second game")
	_check(second.get_node("World/Mobs").get_child_count() > 1, "second game spawned no mobs")
	_check(music.current_track() == music.GAME_TRACK, "game music not playing in the second game")

	var second_menu = second.get_node("CanvasLayer1/InGameMenu")
	second_menu.menu_button.pressed.emit()
	_check_build_labels(second_menu, "Build: dev (fedcba98)")
	second_menu.get_node("Pause/Panel/Margin/VBox/Settings").pressed.emit()
	var second_slider := second_menu.find_child("MusicVolume") as HSlider
	_check(
		second_slider != null and is_equal_approx(second_slider.value, 0.5),
		"slider did not retain Music volume in the next match"
	)
	_check(
		is_equal_approx(second_menu.bomb_aim_slider.value, 1.4),
		"aim slider did not retain sensitivity in the next match"
	)
	DirAccess.remove_absolute(game.save_path)
	DirAccess.remove_absolute(audio.save_path)

	for line in _errors.snapshot():
		printerr("ingame_menu_probe: ERROR logged: %s" % line)
		_fail += 1
	print(
		(
			"Pause build labels: join and disconnect %.1f ms, assertions %.3f ms"
			% [join_usec / 1000.0, _label_usec / 1000.0]
		)
	)
	if _fail == 0:
		print("INGAME_MENU_PROBE_OK")
	quit(0 if _fail == 0 else 1)
