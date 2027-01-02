## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 5

const Profile := preload("res://Scripts/shell/player_profile.gd")
const BUTTON := "CanvasLayer1/ScoreboardButton"
const PANEL := "CanvasLayer1/ScoreboardPanel"
const MENU_SCORES := MENU_PANEL + "/Panel/Margin/VBox/Scores"
const JOIN_TIME := 45.0

var _evidence := OS.get_environment("VERIFY_EVIDENCE_DIR")
var _port: int
var _children: Array[int] = []


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2:
		_port = int(args[1])
		if args[0] == "server":
			var params := MapGenParams.new()
			params.from_dict(JSON.parse_string(args[2]))
			done(await _server(params))
		else:
			done(await _peer())
		return
	var socket := PacketPeerUDP.new()
	if socket.bind(0, "127.0.0.1") != OK:
		done(false)
		return
	_port = socket.get_local_port()
	socket.close()
	root.size = Vector2i(960, 540)
	var ok := await _exercise()
	for pid in _children:
		if OS.is_process_running(pid):
			OS.kill(pid)
	done(ok)


func _exercise() -> bool:
	step("join dedicated server")
	if (
		not _launch("server")
		or not await wait_until(func() -> bool: return _exists("ready"), JOIN_TIME)
	):
		return _error("dedicated server did not start")
	if not _launch("peer") or not await _join("Alder", {"color": "teal", "emblem": "diamond"}):
		return _error("could not join")
	var panel: ScoreboardPanel = current_scene.get_node(PANEL)
	var button: Button = current_scene.get_node(BUTTON)
	if not await wait_until(func() -> bool: return panel.sorted_rows().size() == 2, JOIN_TIME):
		return _error("expected two players, excluding the dedicated server")
	if not button.is_visible_in_tree() or panel.is_open():
		return _error("HUD button or initial visibility")
	var at := to_window(button, button.size / 2.0)
	return await _peek(panel, at) and await _pin_and_play(panel, at)


func _peek(panel: ScoreboardPanel, at: Vector2) -> bool:
	step("hold to peek")
	await _touch(at, true)
	await create_timer(0.35).timeout
	if (
		not panel.is_open()
		or not root.get_visible_rect().grow(-4.0).encloses(panel.get_global_rect())
	):
		return _error("held scoreboard or landscape margins")
	await snapshot("scoreboard-held")
	await _touch(at, false)
	if panel.is_open():
		return _error("release did not hide the scoreboard")
	return true


func _pin_and_play(panel: ScoreboardPanel, at: Vector2) -> bool:
	step("double tap to pin")
	await _tap_at(at)
	await _tap_at(at)
	if not panel.is_open():
		return _error("double tap did not pin the scoreboard")
	_write("award")
	if not await wait_until(
		func() -> bool: return _matches_server(panel) and _exists("peer-matched"), JOIN_TIME
	):
		return _error("both clients did not see the server's live scores")
	await snapshot("scoreboard-pinned")

	step("move and attack while pinned")
	var before := hero().position
	await hold("ui_left", 20)
	if before.distance_to(hero().position) < 1.0:
		await hold("ui_right", 20)
	await tap("attack")
	var attacked := await wait_until(hero().sword_active, 2.0)
	if before.distance_to(hero().position) < 1.0 or not attacked or not panel.is_open():
		return _error("pinned scoreboard interfered with play")
	step("peer leaves")
	_write("leave")
	if not await wait_until(func() -> bool: return _shows_offline(panel), JOIN_TIME):
		return _error("row did not show offline and last seen")
	await snapshot("scoreboard-player-offline")
	return await _dismiss(panel, at)


func _dismiss(panel: ScoreboardPanel, at: Vector2) -> bool:
	await _tap_at(at)
	if panel.is_open():
		return _error("single tap did not dismiss the pin")
	await _tap_at(at)
	await _tap_at(at)
	if not panel.is_open():
		return _error("could not pin again")
	await _tap_at(at)
	await _tap_at(at)
	return not panel.is_open()


func _server(params: MapGenParams) -> bool:
	if change_scene_to_file(MAIN) != OK:
		return false
	await process_frame
	await process_frame
	if current_scene.start_dedicated_server(_port, params) != OK:
		return false
	_write("ready")
	if not await wait_until(func() -> bool: return _exists("award"), JOIN_TIME * 2.0):
		return false
	var points: Points = current_scene.get_node("Points")
	var sessions := current_scene.get_node("PlayerSessions")
	var totals := {}
	for peer_id: int in sessions.presence.online_players:
		var player_name: String = sessions.name_for(peer_id)
		points.award(peer_id, 23 if player_name == "Alder" else 11, "scoreboard fixture")
		totals[player_name] = points.total_of(peer_id)
	_write("totals", JSON.stringify(totals))
	await wait_until(func() -> bool: return false, JOIN_TIME * 2.0)
	return true


func _peer() -> bool:
	if not await _join("Birch", {"color": "gold", "emblem": "crown"}):
		return false
	var panel: ScoreboardPanel = current_scene.get_node(PANEL)
	await click(MENU_BUTTON)
	await click(MENU_SCORES)
	if not await wait_until(func() -> bool: return _matches_server(panel), JOIN_TIME):
		return false
	_write("peer-matched")
	if not await wait_until(func() -> bool: return _exists("leave"), JOIN_TIME):
		return false
	current_scene.quit_game()
	return true


func _join(player_name: String, appearance: Dictionary) -> bool:
	var profile := Profile.new()
	profile.set_username(player_name)
	profile.set_appearance(appearance)
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, JOIN_TIME):
		return false
	await click(MULTIPLAYER_BUTTON)
	current_scene.address_entry.text = "127.0.0.1:%d" % _port
	await click(JOIN_BUTTON)
	return await wait_until(func() -> bool: return hero() != null, JOIN_TIME)


func _matches_server(panel: ScoreboardPanel) -> bool:
	if not _exists("totals"):
		return false
	var totals: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(_evidence.path_join("totals"))
	)
	if not totals is Dictionary or not totals.has_all(["Alder", "Birch"]):
		return false
	var drawn := _labels(panel)
	if not drawn.has("Players · 2 online"):
		return false
	var sessions := current_scene.get_node("PlayerSessions")
	for player_name in totals:
		var self_name: bool = player_name == sessions.name_for(get_multiplayer().get_unique_id())
		var label := "%s%s  %d" % [player_name, " (You)" if self_name else "", totals[player_name]]
		if not drawn.has(label):
			return false
	return true


func _shows_offline(panel: ScoreboardPanel) -> bool:
	var drawn := _labels(panel)
	if not drawn.has("Players · 1 online"):
		return false
	for label in drawn:
		if (
			label.begins_with("Offline · ")
			and label.ends_with(" UTC")
			and panel.sorted_rows().size() == 1
		):
			return true
	return false


func _labels(panel: ScoreboardPanel) -> PackedStringArray:
	var result := PackedStringArray()
	for node in panel.find_children("*", "Label", true, false):
		if node.visible:
			result.append(node.text)
	return result


func _tap_at(at: Vector2) -> void:
	await _touch(at, true)
	await _touch(at, false)


func _touch(at: Vector2, pressed: bool) -> void:
	Input.flush_buffered_events()
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = pressed
	Input.parse_input_event(event)
	await process_frame


func _launch(role: String) -> bool:
	var env := ["FLAGORIA_SERVER_TRANSPORT=enet", "FLAGORIA_SERVER_PASSWORD="]
	for key in ["XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME"]:
		var path := OS.get_environment(key).path_join(role)
		DirAccess.make_dir_recursive_absolute(path)
		env.append("%s=%s" % [key, path])
	var params := [
		"--headless",
		"--path",
		ProjectSettings.globalize_path("res://"),
		"--script",
		get_script().resource_path,
		"--",
		role,
		str(_port)
	]
	if role == "server":
		env.append("FLAGORIA_SERVER_REQUIRE_INVITE=0")
		params.append(JSON.stringify(root.get_node("MapGen").params.to_dict()))
	var pid := OS.create_process("/usr/bin/env", env + [OS.get_executable_path()] + params)
	if pid <= 0:
		return false
	_children.append(pid)
	return true


func _write(name: String, contents := "") -> void:
	var path := _evidence.path_join(name)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	file.store_string(contents)
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)


func _exists(name: String) -> bool:
	return FileAccess.file_exists(_evidence.path_join(name))


func _error(message: String) -> bool:
	printerr("multiplayer scoreboard: " + message)
	return false
