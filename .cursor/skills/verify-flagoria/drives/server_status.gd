## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const SavedServers := preload("res://Scripts/shell/saved_servers.gd")
const SAVED_LIST := MULTIPLAYER_VIEW + "/SavedScroll/SavedServers"
const ADDRESS_FIELD := MULTIPLAYER_VIEW + "/Actions/AddressEntry"

var _full := TCPServer.new()
var _unresponsive := TCPServer.new()
var _socket: WebSocketPeer


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1600, 1200)
	if _full.listen(0, "127.0.0.1") != OK or _unresponsive.listen(0, "127.0.0.1") != OK:
		_fail("could not start the local status fixtures")
		return
	var full := "ws://127.0.0.1:%d" % _full.get_local_port()
	var offline := "ws://127.0.0.1:%d" % _unresponsive.get_local_port()
	var config := ConfigFile.new()
	config.set_value(SavedServers.SECTION, SavedServers.KEY, PackedStringArray([full, offline]))
	if config.save(SavedServers.PATH) != OK or change_scene_to_file(MAIN) != OK:
		_fail("could not open the game with the local status fixtures")
		return
	if not await wait_until(menu_root_visible, START_TIMEOUT_S):
		_fail("main menu did not open")
		return
	process_frame.connect(_serve_full_status)
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	step("open Multiplayer with a full and an unresponsive server")
	await click(MULTIPLAYER_BUTTON)
	var rows := current_scene.get_node(SAVED_LIST)
	if rows.get_child_count() != 2:
		_fail("expected two saved WebSocket servers")
		return
	var full_row := rows.get_child(0) as Button
	var offline_row := rows.get_child(1) as Button
	await click(str(current_scene.get_path_to(full_row)))
	if current_scene.get_node(ADDRESS_FIELD).text != full:
		_fail("status checks blocked selecting a server")
		return
	if not await wait_until(
		func() -> bool:
			return full_row.text.begins_with("2/2 Full") and offline_row.text.begins_with("Offline"),
		4.0
	):
		_fail("expected 2/2 Full and Offline, got %s and %s" % [full_row.text, offline_row.text])
		return
	var scroll := rows.get_parent() as ScrollContainer
	if (
		not scroll.get_global_rect().encloses(full_row.get_global_rect())
		or not scroll.get_global_rect().encloses(offline_row.get_global_rect())
	):
		_fail("the status evidence needs both saved rows visible")
		return
	await snapshot("multiplayer-server-status")
	done(true)


func _serve_full_status() -> void:
	if _socket == null and _full.is_connection_available():
		_socket = WebSocketPeer.new()
		_socket.accept_stream(_full.take_connection())
	if _socket == null:
		return
	_socket.poll()
	if _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.close(4000, '{"online":2,"limit":2}')
	elif _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_socket = null
