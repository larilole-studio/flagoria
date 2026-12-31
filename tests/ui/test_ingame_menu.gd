extends "res://tests/helpers/dedicated_join_helpers.gd"
## In-game menu and the quit prompt on Back.


func _test_ingame_menu_open_resume() -> int:
	## During a match the HUD's three-bar menu button, or Esc, opens the in-game menu
	## and Resume, or Esc again, closes it. On the main menu Esc does nothing.
	## A closed menu leaves the open map to pinch zoom; an open one covers it.
	print("-- test_ingame_menu_open_resume")
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var cam := Camera2D.new()
	var zoom := Node.new()
	zoom.set_script(load("res://Scripts/player/map_zoom.gd"))
	cam.add_child(zoom)
	root.add_child(cam)
	await process_frame
	var menu = scene.get_node_or_null("CanvasLayer1/InGameMenu")
	if menu == null:
		printerr("FAIL ingame_menu_open_resume: no in-game menu in the HUD")
		cam.queue_free()
		scene.queue_free()
		await process_frame
		return 1
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	menu._unhandled_input(esc)
	if menu.is_open() or menu.menu_button.is_visible_in_tree():
		printerr("FAIL ingame_menu_open_resume: menu reachable from the main menu")
		fail += 1
	scene.get_node("CanvasLayer1").show()  # as Host and Join do
	var centre: Vector2 = scene.get_viewport().get_visible_rect().get_center()
	var corner: Vector2 = menu.menu_button.get_global_rect().get_center()
	if (
		not menu.menu_button.is_visible_in_tree()
		or not zoom.starts_on_hud(corner)
		or zoom.starts_on_hud(centre)
	):
		printerr(
			"FAIL ingame_menu_open_resume: Menu button not shown, or the closed menu covers the map"
		)
		fail += 1
	# A compact three-bar icon button, still a phone-sized tap target at
	# 1280x720, clear of the hearts and points in the other corner.
	var button_rect: Rect2 = menu.menu_button.get_global_rect()
	var tap_px: float = button_rect.size.x * 1280.0 / scene.get_viewport().get_visible_rect().size.x
	var hearts_rect: Rect2 = (_hud_on_canvas(scene, "HeartsHud") as Control).get_global_rect()
	var score_rect: Rect2 = (_hud_on_canvas(scene, "ScoreHud") as Control).get_global_rect()
	var menu_box := menu.menu_button.get_theme_stylebox("normal") as StyleBoxTexture
	if (
		menu.menu_button.text != ""
		or menu_box == null
		or menu_box.texture == null
		or menu_box.texture.get_size() != Vector2(24, 24)
		or menu.menu_button.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		or button_rect.size.x != button_rect.size.y
		or tap_px < 40.0
		or button_rect.intersects(hearts_rect)
		or button_rect.intersects(score_rect)
	):
		printerr(
			(
				"FAIL ingame_menu_open_resume: menu button text=%s tex=%s rect=%s (%s px at 1280x720)"
				% [
					menu.menu_button.text,
					menu_box.texture if menu_box != null else null,
					button_rect,
					tap_px
				]
			)
		)
		fail += 1
	menu.menu_button.pressed.emit()
	if not menu.is_open() or not zoom.starts_on_hud(centre):
		printerr("FAIL ingame_menu_open_resume: Menu button did not open the panel over the map")
		fail += 1
	menu.resume_button.pressed.emit()
	if menu.is_open() or not menu.menu_button.visible:
		printerr("FAIL ingame_menu_open_resume: Resume did not close the panel")
		fail += 1
	menu._unhandled_input(esc)
	var opened_by_esc: bool = menu.is_open()
	menu._unhandled_input(esc)
	if not opened_by_esc or menu.is_open():
		printerr(
			(
				"FAIL ingame_menu_open_resume: Esc open=%s, second Esc open=%s"
				% [opened_by_esc, menu.is_open()]
			)
		)
		fail += 1
	var hud: CanvasLayer = scene.get_node("CanvasLayer1")
	var board: ScoreboardPanel = hud.get_node("ScoreboardPanel")
	var points: Points = scene.get_node("Points")
	points.award(1, 7, "test")
	board.bind(points, 1)
	menu.menu_button.pressed.emit()
	var scores := menu.get_node_or_null("Pause/Panel/Margin/VBox/Scores") as Button
	if scores != null and scores.is_visible_in_tree() and scores.text == "Scores":
		scores.pressed.emit()
	if (
		menu.is_open()
		or not board.is_open()
		or board.display_lines() != PackedStringArray(["You  7"])
	):
		printerr(
			"FAIL ingame_menu_open_resume: Scores did not replace the menu with the scoreboard"
		)
		fail += 1
	if hud.has_node("ScoreboardToggle"):
		printerr("FAIL ingame_menu_open_resume: scoreboard toggle is still on the HUD")
		fail += 1
	cam.queue_free()
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_ingame_menu_open_resume")
	return fail


func _test_ingame_menu_leave() -> int:
	## Main menu in the in-game menu returns to the main menu with no network
	## peer, players or errors left, and a second Singleplayer world starts.
	## Runs tests/ingame_menu_probe.gd in its own process: leaving reloads the
	## current scene, which this test runner does not have.
	print("-- test_ingame_menu_leave")
	var started := Time.get_ticks_msec()
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL ingame_menu_leave: no free UDP port")
		return 1
	var fixture := {
		"FLAGORIA_BUILD_VERSION": "v1.4.0-test.49",
		"FLAGORIA_BUILD_COMMIT": "89abcdef",
		"FLAGORIA_SERVER_TRANSPORT": "enet",
	}
	var previous := {}
	for key in fixture:
		if OS.has_environment(key):
			previous[key] = OS.get_environment(key)
		OS.set_environment(key, fixture[key])
	var host := start_dedicated_test_host(port)
	for key in fixture:
		if previous.has(key):
			OS.set_environment(key, previous[key])
		else:
			OS.unset_environment(key)
	if host.is_empty():
		return 1
	if not await wait_for_dedicated_test_host(host, port):
		printerr("FAIL ingame_menu_leave: server did not listen\n", dedicated_test_host_log(host))
		stop_dedicated_test_host(host)
		return 1
	var setup_ms := Time.get_ticks_msec() - started
	var output := []
	var code := (
		OS
		. execute(
			OS.get_executable_path(),
			[
				"--headless",
				"--path",
				ProjectSettings.globalize_path("res://"),
				"--quit-after",
				"3000",
				"--script",
				"res://tests/ingame_menu_probe.gd",
				"--",
				str(port),
			],
			output,
			true
		)
	)
	started = Time.get_ticks_msec()
	stop_dedicated_test_host(host)
	setup_ms += Time.get_ticks_msec() - started
	var log_text: String = "".join(output)
	print("Pause build labels: dedicated fixture setup and cleanup %d ms" % setup_ms)
	for line in log_text.split("\n"):
		if line.begins_with("Pause build labels:"):
			print(line)
	if code != 0 or not log_text.contains("INGAME_MENU_PROBE_OK"):
		for line in log_text.split("\n"):
			if line.contains("ingame_menu_probe"):
				printerr(line)
		printerr("FAIL ingame_menu_leave probe exit=%s" % code)
		return 1
	print("PASS test_ingame_menu_leave")
	return 0


func _test_ingame_menu_save() -> int:
	## Save in the in-game menu writes the world being played as a world save
	## that load_world reads back with the same generation inputs, says so
	## under the buttons and keeps the menu open. A second save of the same
	## match replaces that file. A new match gets its own file. Before the
	## world has loaded nothing is written.
	print("-- test_ingame_menu_save")
	var fail := 0
	var ui = root.get_node("UiSfx")
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var menu = scene.get_node("CanvasLayer1/InGameMenu")
	scene.get_node("CanvasLayer1").show()  # as Host and Join do
	var before_saves := MapSave.list_saves().size()

	menu.menu_button.pressed.emit()
	if not menu.save_button.is_visible_in_tree() or menu.save_button.text != "Save":
		printerr("FAIL ingame_menu_save: singleplayer should show Save")
		fail += 1
	var panel: Control = menu.get_node("Pause/Panel")
	var empty_height: float = panel.get_combined_minimum_size().y

	# The world as Host or Join leaves it: resolved seeds in world_params.
	var params := MapGenParams.make_defaults()
	params.altitude_seed = 4242
	params.ensure_seeds()
	params.water_max_alt = 0.37
	scene.world_params = params
	ui._last_ms.clear()
	var before_sfx: Dictionary = ui.plays.duplicate()
	menu.save_button.pressed.emit()
	var saves := MapSave.list_saves()
	var paths: Array[String] = []
	for row in saves:
		paths.append(row["path"])
	if saves.size() != before_saves + 1:
		printerr(
			"FAIL ingame_menu_save: Save wrote %d files, want 1" % (saves.size() - before_saves)
		)
		fail += 1
	else:
		var loaded := MapSave.load_world(saves[0]["path"])
		if (
			loaded["error"] != ""
			or loaded["version"] != MapSave.FORMAT_VERSION
			or loaded["world"].params.to_dict() != params.to_dict()
		):
			printerr(
				(
					"FAIL ingame_menu_save: load_world error=%s version=%s same inputs=%s"
					% [
						loaded["error"],
						loaded["version"],
						(
							loaded["world"] != null
							and loaded["world"].params.to_dict() == params.to_dict()
						)
					]
				)
			)
			fail += 1
		var save_name: String = saves[0]["name"]
		var want := (
			"Saved: %s %s" % [save_name.substr(5, 5), save_name.substr(11, 5).replace("-", ":")]
		)
		if menu.status_label.text != want or not menu.status_label.is_visible_in_tree():
			printerr(
				(
					"FAIL ingame_menu_save: status '%s' for save %s, want '%s'"
					% [menu.status_label.text, save_name, want]
				)
			)
			fail += 1
		# One line, and the panel keeps the height it had before the save.
		var height: float = panel.get_combined_minimum_size().y
		if menu.status_label.get_line_count() != 1 or height != empty_height:
			printerr(
				(
					"FAIL ingame_menu_save: status on %d lines, panel %s tall, %s before the save"
					% [menu.status_label.get_line_count(), height, empty_height]
				)
			)
			fail += 1
	if not menu.is_open() or _ui_plays_since(ui, before_sfx).get("saved", 0) != 1:
		printerr(
			(
				"FAIL ingame_menu_save: menu open=%s, sounds %s"
				% [menu.is_open(), _ui_plays_since(ui, before_sfx)]
			)
		)
		fail += 1

	# A second save of this match replaces the same file.
	var again: Dictionary = menu.save_world()
	if (
		again["error"] != ""
		or again["path"] != paths[0]
		or MapSave.list_saves().size() != before_saves + 1
	):
		printerr(
			(
				"FAIL ingame_menu_save: second save error=%s path=%s, %d files"
				% [again["error"], again["path"], MapSave.list_saves().size() - before_saves]
			)
		)
		fail += 1
	# A new match gets its own file and does not replace the first.
	scene.save_name = ""
	var fresh: Dictionary = menu.save_world()
	paths.append(fresh["path"])
	if (
		fresh["error"] != ""
		or fresh["path"] == paths[0]
		or MapSave.list_saves().size() != before_saves + 2
	):
		printerr(
			(
				"FAIL ingame_menu_save: new match error=%s path=%s, %d files"
				% [fresh["error"], fresh["path"], MapSave.list_saves().size() - before_saves]
			)
		)
		fail += 1
	var stamp: String = menu.auto_save_name(
		{"year": 2026, "month": 3, "day": 4, "hour": 5, "minute": 6, "second": 7}
	)
	if stamp != "2026-03-04 05-06-07" or stamp.validate_filename() != stamp:
		printerr("FAIL ingame_menu_save: auto name %s" % stamp)
		fail += 1

	# Before the world has loaded nothing is written.
	scene.world_params = null
	var early: Dictionary = menu.save_world()
	if (
		early["error"] == ""
		or MapSave.list_saves().size() != before_saves + 2
		or not menu.status_label.text.begins_with("Not saved")
	):
		printerr(
			(
				"FAIL ingame_menu_save: save before the world loaded error=%s status=%s"
				% [early["error"], menu.status_label.text]
			)
		)
		fail += 1

	menu.resume_button.pressed.emit()
	if menu.status_label.text != "":
		printerr("FAIL ingame_menu_save: status '%s' kept after Resume" % menu.status_label.text)
		fail += 1
	for path in paths:
		DirAccess.remove_absolute(path)
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_ingame_menu_save")
	return fail


func _test_ingame_menu_client_has_no_save() -> int:
	print("-- test_ingame_menu_client_has_no_save")
	var host := Node.new()
	root.add_child(host)
	var host_api := SceneMultiplayer.new()
	var client_api := SceneMultiplayer.new()
	var host_peer := ENetMultiplayerPeer.new()
	var client_peer := ENetMultiplayerPeer.new()
	var port := _free_udp_port()
	var fail := 0
	var client := open_rpc_test_scene(client_api)
	set_multiplayer(host_api, host.get_path())
	if port == 0 or host_peer.create_server(port) != OK:
		printerr("FAIL ingame_menu_client_has_no_save: could not start a host")
		fail = 1
	elif client_peer.create_client("127.0.0.1", port) != OK:
		printerr("FAIL ingame_menu_client_has_no_save: could not start a client")
		fail = 1
	else:
		host_api.multiplayer_peer = host_peer
		client_api.multiplayer_peer = client_peer
		if not await _client_connected(host_api, client_peer):
			printerr("FAIL ingame_menu_client_has_no_save: client did not connect")
			fail = 1
		else:
			client.get_node("CanvasLayer1").show()
			var menu = client.get_node("CanvasLayer1/InGameMenu")
			menu.menu_button.pressed.emit()
			if not menu.resume_button.is_visible_in_tree() or menu.save_button.is_visible_in_tree():
				printerr("FAIL ingame_menu_client_has_no_save: client menu should omit Save")
				fail = 1
	set_multiplayer(null, host.get_path())
	client_peer.close()
	host_peer.close()
	host.queue_free()
	await close_rpc_test_scene(client)
	if fail == 0:
		print("PASS test_ingame_menu_client_has_no_save")
	return fail


func _test_quit_prompt_on_back() -> int:
	## Back (Android) or closing the window asks "Do you want to quit?"
	## instead of exiting, on the main menu and in a match. Cancel, Esc or a
	## second back closes the prompt and the game carries on; Quit closes the
	## network session and quits. The world is not paused behind the prompt.
	print("-- test_quit_prompt_on_back")
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var prompt = scene.get_node_or_null("QuitLayer/QuitPrompt")
	if prompt == null:
		printerr("FAIL quit_prompt_on_back: no quit prompt in the main scene")
		scene.queue_free()
		await process_frame
		return 1
	var quits := []
	scene.quit_hook = func() -> void: quits.append(true)

	var top: Control = scene.get_node("CanvasLayer2/MainMenu/RootLayout/Controls")
	top.get_node("WorldsButton").pressed.emit()
	var worlds: Control = scene.get_node("CanvasLayer2/WorldsPanel/Margin/VBox")
	worlds.get_node("Body/Actions/MapSettingsButton").pressed.emit()
	var map_panel: Control = scene.get_node("CanvasLayer2/MapAdminPanel")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if map_panel.is_visible_in_tree() or not worlds.is_visible_in_tree() or prompt.is_open():
		printerr("FAIL quit_prompt_on_back: Map Settings back did not return to Worlds")
		fail += 1
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if worlds.is_visible_in_tree() or not top.is_visible_in_tree() or prompt.is_open():
		printerr("FAIL quit_prompt_on_back: Worlds back did not return to the root")
		fail += 1
	top.get_node("MultiplayerButton").pressed.emit()
	var field: LineEdit = scene.get_node("CanvasLayer2/MainMenu").address_entry
	field.grab_focus()
	var keyboard: NumberPad = scene.get_node("CanvasLayer2/MainMenu/LetterKeyboard")
	var keyboard_open := keyboard.is_visible_in_tree()
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if not keyboard_open or keyboard.is_visible_in_tree() or not field.is_visible_in_tree():
		printerr("FAIL quit_prompt_on_back: first Multiplayer back did not close the keyboard")
		fail += 1
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if field.is_visible_in_tree() or not top.is_visible_in_tree() or prompt.is_open():
		printerr("FAIL quit_prompt_on_back: Multiplayer back did not return to the root")
		fail += 1

	top.get_node("SettingsButton").pressed.emit()
	var settings: Control = scene.get_node("CanvasLayer2/MainMenu/SettingsPanel/SettingsLayout")
	settings.get_node("Scroll/SettingsRows/CustomizeHud").pressed.emit()
	var editor: Control = scene.get_node("CanvasLayer1/InGameMenu/HudLayoutEdit")
	var opened := editor.is_visible_in_tree()
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if (
		not opened
		or editor.is_visible_in_tree()
		or not settings.is_visible_in_tree()
		or prompt.is_open()
	):
		printerr("FAIL quit_prompt_on_back: HUD editor back did not return to Settings")
		fail += 1
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if settings.is_visible_in_tree() or not top.is_visible_in_tree() or prompt.is_open():
		printerr("FAIL quit_prompt_on_back: Settings back did not return to the root")
		fail += 1

	# Main menu: back opens the prompt, a second back closes it.
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if not prompt.is_open() or not quits.is_empty():
		printerr(
			(
				"FAIL quit_prompt_on_back: back on the main menu open=%s quits=%d"
				% [prompt.is_open(), quits.size()]
			)
		)
		fail += 1
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if prompt.is_open() or not quits.is_empty():
		printerr(
			(
				"FAIL quit_prompt_on_back: second back did not just close the prompt (open=%s quits=%d)"
				% [prompt.is_open(), quits.size()]
			)
		)
		fail += 1
	# Window close opens it too; Cancel closes it.
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var opened_by_close: bool = prompt.is_open()
	prompt.cancel_button.pressed.emit()
	if not opened_by_close or prompt.is_open() or not quits.is_empty():
		printerr(
			(
				"FAIL quit_prompt_on_back: window close open=%s, after Cancel open=%s quits=%d"
				% [opened_by_close, prompt.is_open(), quits.size()]
			)
		)
		fail += 1

	# In a match (a hosted session): Esc closes the prompt without opening the
	# in-game menu, the world keeps running, and Quit closes the session.
	var port := _free_udp_port()
	scene.session_peer.create_server(port)
	scene.multiplayer.multiplayer_peer = scene.session_peer
	scene.get_node("CanvasLayer1").show()  # as Host and Join do
	var menu = scene.get_node("CanvasLayer1/InGameMenu")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	if prompt.is_open() or menu.is_open():
		printerr(
			(
				"FAIL quit_prompt_on_back: Esc in a match left prompt open=%s, in-game menu open=%s"
				% [prompt.is_open(), menu.is_open()]
			)
		)
		fail += 1
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if not prompt.is_open() or paused or not quits.is_empty():
		printerr(
			(
				"FAIL quit_prompt_on_back: back in a match open=%s paused=%s quits=%d"
				% [prompt.is_open(), paused, quits.size()]
			)
		)
		fail += 1
	prompt.quit_button.pressed.emit()
	if (
		quits.size() != 1
		or not scene.multiplayer.multiplayer_peer is OfflineMultiplayerPeer
		or scene.session_peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED
	):
		printerr(
			(
				"FAIL quit_prompt_on_back: Quit quits=%d peer=%s"
				% [quits.size(), scene.multiplayer.multiplayer_peer]
			)
		)
		fail += 1
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_quit_prompt_on_back")
	return fail
