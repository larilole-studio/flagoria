extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const ADDRESS := MULTIPLAYER_VIEW + "/Actions/AddressEntry"
const PASSWORD := MULTIPLAYER_VIEW + "/AccessCredentials/JoinPassword"
const OVERLAY := "CanvasLayer2/MainMenu/JoinOverlay/Rows"
const REJOIN := OVERLAY + "/Actions/Retry"
const SEED_PASSWORD := "rejoin fixture"
const APPEARANCE := {"color": "gold", "emblem": "diamond"}
const JOIN_PICKER := MULTIPLAYER_VIEW + "/AppearancePicker"

var _listener := TCPServer.new()
var _client: StreamPeerTCP
var _upstream: StreamPeerTCP
var _server_port := 0
var _server_pid := -1
var _out := ""


func run() -> void:
	var ok := await _exercise()
	_drop_link()
	_listener.stop()
	if _server_pid > 0 and OS.is_process_running(_server_pid):
		OS.kill(_server_pid)
	done(ok)


func _exercise() -> bool:
	if _listener.listen(0, "127.0.0.1") != OK or change_scene_to_file(MAIN) != OK:
		return _error("could not start the relay and menu")
	process_frame.connect(_relay_frame)
	if not await wait_until(menu_root_visible, START_TIMEOUT_S):
		return _error("main menu did not open")
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	return await _open_rejoin() and await _protected_rejoin()


func _open_rejoin() -> bool:
	step("join the open server through the relay")
	if not await _start_server("") or not await _join(""):
		return _error("open server join failed")
	var first_peer := _peer_id()
	if not await wait_until(func() -> bool: return _appearance() == APPEARANCE, 8.0):
		return _error("initial join did not apply the chosen appearance")
	step("move and place a wall through the HUD")
	var wall := await _build_wall()
	if wall == Vector2i.MAX or not await _server_sees_wall(wall):
		return _error("wall placement did not sync (balance %s)" % _balance())
	var balance := _balance()
	var position := hero().position

	step("drop the relay and choose Rejoin")
	if not await _disconnect():
		return _error("client did not offer Rejoin")
	await snapshot("disconnected")
	await click(REJOIN)
	if not await wait_until(
		func() -> bool:
			return (
				_match_visible()
				and _peer_id() != first_peer
				and hero().position.distance_to(position) < 8.0
				and _balance() == balance
				and _appearance() == APPEARANCE
				and current_scene.get_node(WORLD_MAP).has_wall(wall)
				and _players().keys() == [str(_peer_id())]
			),
		START_TIMEOUT_S
	):
		return _error("rejoined peer did not restore wall, balance, and position")
	return await _leave()


func _leave() -> bool:
	var report_path := "CanvasLayer1/AwaySummary"
	if not await wait_until(func() -> bool: return current_scene.has_node(report_path), 8.0):
		return _error("the returning player did not receive the away summary")
	var report := current_scene.get_node(report_path)
	var dismiss := report.find_child("Dismiss", true, false) as Button
	await process_frame
	await process_frame
	await click(str(current_scene.get_path_to(dismiss)))
	if not await wait_until(func() -> bool: return not current_scene.has_node(report_path), 4.0):
		return _error("the away summary did not close")
	await snapshot("rejoined")

	step("leave through the in-game menu")
	await click(MENU_BUTTON)
	var pause := current_scene.get_node(MENU_PANEL) as Control
	if not await wait_until(pause.is_visible_in_tree, 4.0):
		return _error("pause menu did not open")
	await click(MENU_PANEL + "/Panel/Margin/VBox/MainMenu")
	if not await wait_until(menu_root_visible, 8.0):
		return _error("voluntary leave did not return to the main menu")
	_drop_link()
	OS.kill(_server_pid)
	return true


func _protected_rejoin() -> bool:
	step("drop the protected server connection and cancel its password prompt")
	if not await _start_server(SEED_PASSWORD) or not await _join(SEED_PASSWORD):
		return _error("protected server join failed")
	if not await _disconnect():
		return _error("protected connection did not offer Rejoin")
	await click(REJOIN)
	var field := current_scene.get_node(PASSWORD) as LineEdit
	if (
		not field.is_visible_in_tree()
		or not field.secret
		or not field.text.is_empty()
		or current_scene.get_node(ADDRESS).text != _endpoint()
		or current_scene.get_node(JOIN_PICKER).choice() != APPEARANCE
	):
		return _error("Rejoin did not open blank masked password entry")
	await snapshot("rejoin-password")
	step("cancel the password prompt")
	await click(MULTIPLAYER_VIEW + "/Actions/BackButton")
	return (
		await wait_until(menu_root_visible, 4.0) or _error("Cancel did not return to the main menu")
	)


func _server_sees_wall(wall: Vector2i) -> bool:
	var wall_file := FileAccess.open(_out.get_base_dir().path_join("wall-target"), FileAccess.WRITE)
	if wall_file == null:
		return false
	wall_file.store_var(wall)
	wall_file.close()
	return await wait_until(func() -> bool: return _server().has("built_wall"), 8.0)


func _build_wall() -> Vector2i:
	var start := hero().position
	for action: String in ["ui_right", "ui_left", "ui_down", "ui_up"]:
		await hold(action, 12)
		if hero().position.distance_to(start) >= 4.0:
			break
	if hero().position.distance_to(start) < 4.0:
		return Vector2i.MAX

	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var interaction := current_scene.get_node(INTERACTION) as Interaction
	var origin := map.local_to_map(hero().position)
	if not await wait_until(
		func() -> bool: return current_scene.get_node("PlayerSessions").is_admin(_peer_id()), 8.0
	):
		return Vector2i.MAX
	await grant_resources()
	if not await wait_until(func() -> bool: return _balance().x >= 4, 8.0):
		return Vector2i.MAX
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.WALL)
	var placer := ConstructionPlacer.new(map)
	for offset: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
		var cell := origin + offset
		if not placer.can_place_geometry(BuildCosts.WALL_BLOCK, [cell]).is_empty():
			continue
		var center := root.get_visible_rect().get_center()
		var from := interaction.build.cell_at(center)
		var finger := root.get_final_transform() * (center + Vector2(0, -48))
		var delta := to_window(map, map.map_to_local(cell)) - to_window(map, map.map_to_local(from))
		await BuildDrag.drag_touch(self, finger, finger + delta)
		var before := _balance().x
		await click("CanvasLayer1/WallAction")
		if await wait_until(
			func() -> bool: return map.has_wall(cell) and _balance().x < before, 4.0
		):
			return cell
	return Vector2i.MAX


func _join(password: String) -> bool:
	await click(MULTIPLAYER_BUTTON)
	await _enter_field(ADDRESS, _endpoint())
	await click(JOIN_PICKER + "/Appearance")
	var editor := current_scene.get_node("CanvasLayer2/JoinAppearanceEditor")
	for name: String in ["ColorGold", "EmblemDiamond", "Done"]:
		await click(str(current_scene.get_path_to(editor.find_child(name, true, false))))
	if not password.is_empty():
		await _enter_field(PASSWORD, password)
	await click(JOIN_BUTTON)
	return await wait_until(
		func() -> bool: return _match_visible() and _players().has(str(_peer_id())), START_TIMEOUT_S
	)


func _match_visible() -> bool:
	return hero() != null and current_scene.get_node(MENU_BUTTON).is_visible_in_tree()


func _enter_field(path: String, value: String) -> void:
	await _enter_text(path, value)
	var keyboard := current_scene.get_node("CanvasLayer2/MainMenu/LetterKeyboard")
	await click(str(current_scene.get_path_to(keyboard.find_child("OK", true, false))))


func _disconnect() -> bool:
	_drop_link()
	return await wait_until(
		func() -> bool:
			var button := (
				current_scene.get_node_or_null(REJOIN) as Button if current_scene else null
			)
			return button != null and button.is_visible_in_tree() and button.text == "Rejoin",
		8.0
	)


func _start_server(password: String) -> bool:
	var reservation := TCPServer.new()
	if reservation.listen(0, "127.0.0.1") != OK:
		return false
	_server_port = reservation.get_local_port()
	reservation.stop()
	var scratch := "user://rejoin-drive-%d/%d" % [OS.get_process_id(), _server_port]
	var directory := ProjectSettings.globalize_path(scratch)
	DirAccess.make_dir_recursive_absolute(directory)
	_out = directory.path_join("server.json")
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
				"--out=" + _out,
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
		and await wait_until(func() -> bool: return _server().get("id") == "1", START_TIMEOUT_S)
	)


func _relay_frame() -> void:
	if _client == null and _listener.is_connection_available():
		_client = _listener.take_connection()
		_upstream = StreamPeerTCP.new()
		if _upstream.connect_to_host("127.0.0.1", _server_port) != OK:
			_drop_link()
	if _client == null:
		return
	_client.poll()
	_upstream.poll()
	if _client.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_drop_link()
	elif _upstream.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		_forward(_client, _upstream)
		_forward(_upstream, _client)
	elif _upstream.get_status() != StreamPeerTCP.STATUS_CONNECTING:
		_drop_link()


func _forward(from: StreamPeerTCP, to: StreamPeerTCP) -> void:
	var available := mini(from.get_available_bytes(), 16384)
	if available > 0:
		to.put_data(from.get_data(available)[1])


func _drop_link() -> void:
	if _client != null:
		_client.disconnect_from_host()
		_upstream.disconnect_from_host()
		_client = null
		_upstream = null


func _server() -> Dictionary:
	if not FileAccess.file_exists(_out):
		return {}
	var state: Variant = JSON.parse_string(FileAccess.get_file_as_string(_out))
	return state if state is Dictionary else {}


func _players() -> Dictionary:
	return _server().get("players", {})


func _appearance() -> Dictionary:
	return current_scene.get_node("PlayerSessions").appearance_for(_peer_id())


func _endpoint() -> String:
	return "ws://127.0.0.1:%d" % _listener.get_local_port()


func _balance() -> Vector2i:
	return BuildCosts.balance(current_scene.get_node(INVENTORY))


func _peer_id() -> int:
	return get_multiplayer().get_unique_id()


func _error(reason: String) -> bool:
	printerr("dedicated_rejoin: " + reason)
	return false
