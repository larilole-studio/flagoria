extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const ADDRESS := MULTIPLAYER_VIEW + "/Actions/AddressEntry"
const PASSWORD := MULTIPLAYER_VIEW + "/AccessCredentials/JoinPassword"
const OVERLAY := "CanvasLayer2/MainMenu/JoinOverlay/Rows"
const REJOIN := OVERLAY + "/Actions/Retry"
const PASSWORD_CANCEL := MULTIPLAYER_VIEW + "/Actions/BackButton"
const JOIN_NAME := MULTIPLAYER_VIEW + "/JoinName"
const JOIN_STATUS := MULTIPLAYER_VIEW + "/JoinStatus"
const USERNAME := "Resume Player"
const SEED_PASSWORD := "rejoin fixture"
const APPEARANCE := {"color": "gold", "emblem": "diamond"}
const JOIN_PICKER := MULTIPLAYER_VIEW + "/AppearancePicker"

var server_output := ""
var _listener := TCPServer.new()
var _client: StreamPeerTCP
var _upstream: StreamPeerTCP
var _server_port := 0
var _server_pid := -1


func run() -> void:
	var ok := await _open_menu() and await exercise()
	drop_link()
	_listener.stop()
	stop_server()
	finish(ok)


func _open_menu() -> bool:
	if _listener.listen(0, "127.0.0.1") != OK or change_scene_to_file(MAIN) != OK:
		return fail_row("could not start the relay and menu")
	process_frame.connect(_relay_frame)
	if not await wait_until(menu_root_visible, START_TIMEOUT_S):
		return fail_row("main menu did not open")
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	return true


func exercise() -> bool:
	return false


func finish(ok: bool) -> void:
	done(ok)


func stop_server() -> void:
	if _server_pid > 0 and OS.is_process_running(_server_pid):
		OS.kill(_server_pid)
	_server_pid = -1


func leave_match() -> bool:
	await click(MENU_BUTTON)
	var pause := current_scene.get_node(MENU_PANEL) as Control
	if not await wait_until(pause.is_visible_in_tree, 4.0):
		return false
	await click(MENU_PANEL + "/Panel/Margin/VBox/MainMenu")
	return await wait_until(menu_root_visible, 8.0)


func dismiss_away_summary() -> bool:
	var path := "CanvasLayer1/AwaySummary"
	if not await wait_until(func() -> bool: return current_scene.has_node(path), 8.0):
		return false
	var dismiss := current_scene.get_node(path).find_child("Dismiss", true, false) as Button
	await click(str(current_scene.get_path_to(dismiss)))
	return await wait_until(func() -> bool: return not current_scene.has_node(path), 4.0)


func rejoin_visible() -> bool:
	var button := current_scene.get_node_or_null(REJOIN) as Button if current_scene else null
	return button != null and button.is_visible_in_tree() and button.text == "Rejoin"


func join_server(password: String) -> bool:
	await click(MULTIPLAYER_BUTTON)
	if current_scene.get_node(ADDRESS).text != endpoint():
		await _enter_field(ADDRESS, endpoint())
	if current_scene.get_node(JOIN_NAME).text != USERNAME:
		await _enter_text(JOIN_NAME, USERNAME)
	await click(JOIN_PICKER + "/Appearance")
	var editor := current_scene.get_node("CanvasLayer2/JoinAppearanceEditor")
	for name: String in ["ColorGold", "EmblemDiamond", "Done"]:
		await click(str(current_scene.get_path_to(editor.find_child(name, true, false))))
	if not password.is_empty():
		await _enter_field(PASSWORD, password)
	await click(JOIN_BUTTON)
	return await wait_until(
		func() -> bool: return match_visible() and players().has(str(peer_id())), START_TIMEOUT_S
	)


func visible_status(path: String) -> String:
	var label := current_scene.get_node_or_null(path) as Label if current_scene else null
	return label.text if label != null and label.is_visible_in_tree() else ""


func match_visible() -> bool:
	return hero() != null and current_scene.get_node(MENU_BUTTON).is_visible_in_tree()


func _enter_field(path: String, value: String) -> void:
	await _enter_text(path, value)
	var keyboard := current_scene.get_node("CanvasLayer2/MainMenu/LetterKeyboard")
	await click(str(current_scene.get_path_to(keyboard.find_child("OK", true, false))))


func disconnect_until_rejoin() -> bool:
	drop_link()
	return await wait_until(rejoin_visible, 8.0)


func start_server(password: String) -> bool:
	var reservation := TCPServer.new()
	if reservation.listen(0, "127.0.0.1") != OK:
		return false
	_server_port = reservation.get_local_port()
	reservation.stop()
	var scratch := "user://rejoin-drive-%d/%d" % [OS.get_process_id(), _server_port]
	var directory := ProjectSettings.globalize_path(scratch)
	DirAccess.make_dir_recursive_absolute(directory)
	server_output = directory.path_join("server.json")
	var settings := {
		"FLAGORIA_SERVER_PASSWORD": password,
		"FLAGORIA_SERVER_REQUIRE_INVITE": "0",
		"XDG_DATA_HOME": directory.path_join("data"),
		"XDG_CONFIG_HOME": directory.path_join("config"),
		"XDG_CACHE_HOME": directory.path_join("cache"),
	}
	var previous := {}
	for key: String in settings:
		previous[key] = OS.get_environment(key)
		OS.set_environment(key, settings[key])
	_server_pid = (
		OS
		. create_process(
			OS.get_executable_path(),
			[
				"--headless",
				"--path",
				ProjectSettings.globalize_path("res://"),
				"--script",
				"res://tests/late_join_probe.gd",
				"--",
				"--port=%d" % _server_port,
				"--out=" + server_output,
				"--dedicated",
				"--websocket",
				"--fixture-admin",
			]
		)
	)
	for key: String in previous:
		OS.set_environment(key, previous[key])
	return (
		_server_pid > 0
		and await wait_until(func() -> bool: return read_server().get("id") == "1", START_TIMEOUT_S)
	)


func _relay_frame() -> void:
	if _client == null and _listener.is_connection_available():
		_client = _listener.take_connection()
		_upstream = StreamPeerTCP.new()
		if _upstream.connect_to_host("127.0.0.1", _server_port) != OK:
			drop_link()
	if _client == null:
		return
	_client.poll()
	_upstream.poll()
	if _client.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		drop_link()
	elif _upstream.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		_forward(_client, _upstream)
		if _client != null:
			_forward(_upstream, _client)
	elif _upstream.get_status() != StreamPeerTCP.STATUS_CONNECTING:
		drop_link()


func _forward(from: StreamPeerTCP, to: StreamPeerTCP) -> void:
	var available := mini(from.get_available_bytes(), 16384)
	if available > 0:
		var packet := from.get_data(available)
		if packet[0] != OK or to.put_data(packet[1]) != OK:
			drop_link()


func drop_link() -> void:
	if _client != null:
		_client.disconnect_from_host()
		_upstream.disconnect_from_host()
		_client = null
		_upstream = null


func read_server() -> Dictionary:
	if not FileAccess.file_exists(server_output):
		return {}
	var state: Variant = JSON.parse_string(FileAccess.get_file_as_string(server_output))
	return state if state is Dictionary else {}


func players() -> Dictionary:
	return read_server().get("players", {})


func appearance() -> Dictionary:
	return current_scene.get_node("PlayerSessions").appearance_for(peer_id())


func endpoint() -> String:
	return "ws://127.0.0.1:%d" % _listener.get_local_port()


func balance() -> Vector2i:
	return BuildCosts.balance(current_scene.get_node(INVENTORY))


func peer_id() -> int:
	return get_multiplayer().get_unique_id()


func fail_row(reason: String) -> bool:
	printerr("dedicated_rejoin: " + reason)
	return false
