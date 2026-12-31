extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42
## Join address: localhost uses port 9786, a bad address is rejected on the
## menu, 127.0.0.1:1 times out with "Could not join 127.0.0.1:1", and
## 127.0.0.1:9799 joins a dedicated server started by this drive (#434).
## The address is typed and Join is clicked. Servers are loopback only.
## Each server loads its own map save, with seeds that are not the client's
## local MapGen fixture. World snapshots wait for those params, then for
## nearby ground cells drawn after that apply.

const SavedServers = preload("res://Scripts/shell/saved_servers.gd")
const ADDRESS := MULTIPLAYER_VIEW + "/Actions/AddressEntry"
const PASSWORD := MULTIPLAYER_VIEW + "/AccessCredentials/JoinPassword"
const PASSWORD_FIXTURE := "invite only"
const SERVER_COMMIT_FIXTURE := "abc12345"
const STATUS := MULTIPLAYER_VIEW + "/JoinStatus"
const JOIN_OVERLAY := "CanvasLayer2/MainMenu/JoinOverlay/Rows"
const MENU := "CanvasLayer2/MainMenu"
const PAUSE_ROWS := MENU_PANEL + "/Panel/Margin/VBox"
const MAIN_MENU_BUTTON := PAUSE_ROWS + "/MainMenu"
## 9x9 around the hero, the same square snapshot() records for foliage.
const NEARBY_RADIUS := 4
const NEARBY_CELLS := (NEARBY_RADIUS * 2 + 1) * (NEARBY_RADIUS * 2 + 1)
const PARAMS_TIMEOUT_S := 10.0
const GROUND_TIMEOUT_S := 10.0

var _pids: Array[int] = []


func run() -> void:
	if not await _start_server(9786) or not await _start_server(9799):
		_end(false)
		return
	step("menu")
	if change_scene_to_file(MAIN) != OK:
		_end(false, "cannot load " + MAIN)
		return
	if not await wait_until(menu_root_visible, START_TIMEOUT_S):
		_end(false, "main menu did not open")
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	var main_version: Label = current_scene.get_node(MENU_ROOT + "/Version")
	if not main_version.is_visible_in_tree() or not main_version.text.begins_with("Build: "):
		_end(false, "main menu does not show the build version")
		return
	var build_text := main_version.text
	await snapshot("main-menu-version")
	await click(MULTIPLAYER_BUTTON)
	if not await wait_until(
		func() -> bool:
			var button: Control = current_scene.get_node(JOIN_BUTTON)
			return button.size.x > 1.0,
		5.0
	):
		_end(false, "join button has no size")
		return

	step("default")
	var udp_host := OS.get_environment("FLAGORIA_VERIFY_UDP_HOST")
	var default_address := "localhost" if udp_host.is_empty() else udp_host
	if not await _type_address(default_address):
		_end(false, "could not type the default-port address")
		return
	await snapshot("default-address")
	var local_altitude := _local_altitude()
	await click(JOIN_BUTTON)
	if not await wait_until(func() -> bool: return hero() != null, 20.0):
		_end(false, "the default address did not spawn a player")
		return
	var default_ready := await _await_server_ground(9786, local_altitude)
	if default_ready == "":
		return
	await snapshot("joined-default")
	var default_ok: bool = (
		str(current_scene._join_host) == default_address
		and int(current_scene._join_port) == 9786
		and hero() != null
		and _server_ground_ready(9786, local_altitude)
	)
	var udp_resolved := default_address if udp_host.is_empty() else udp_host + ":9786"
	if not SavedServers.addresses().has(udp_resolved):
		_end(false, "the working UDP address was not saved")
		return
	print("join_port: saved %s" % udp_resolved)
	if not await _back_to_menu(build_text):
		_end(false, "could not return to the menu after the default join")
		return

	step("invalid")
	if not await _type_address("host:abc"):
		_end(false, "could not type host:abc (field '%s')" % _field().text)
		return
	var started := Time.get_ticks_msec()
	await click(JOIN_BUTTON)
	var status := _status()
	var invalid_ms := Time.get_ticks_msec() - started
	var invalid_ok: bool = (
		status.visible
		and (
			status.text
			== "Enter a hostname or an IPv4 address, and an optional port from 1 to 65535."
		)
		and _menu().visible
		and invalid_ms < 2000
		and _field().text == "host:abc"
	)
	print(
		"join_port: invalid status='%s' field='%s' ms=%d" % [status.text, _field().text, invalid_ms]
	)
	await snapshot("invalid-address")

	if not await _check_unreachable_domain():
		_end(false, "an unreachable domain did not report both transports")
		return

	step("join-9799")
	if not await _type_address("127.0.0.1:9799"):
		_end(false, "could not type 127.0.0.1:9799 (field '%s')" % _field().text)
		return
	local_altitude = _local_altitude()
	await click(JOIN_BUTTON)
	var joined := await wait_until(func() -> bool: return hero() != null, 20.0)
	if not joined:
		_end(false, "127.0.0.1:9799 did not spawn a player (port %s)" % current_scene._join_port)
		return
	var explicit_ready := await _await_server_ground(9799, local_altitude)
	if explicit_ready == "":
		return
	await snapshot("joined-9799")
	var explicit_ok: bool = (
		str(current_scene._join_host) == "127.0.0.1"
		and int(current_scene._join_port) == 9799
		and _field().text == "127.0.0.1:9799"
		and hero() != null
		and _server_ground_ready(9799, local_altitude)
	)
	if not await _back_to_menu() or not await _start_server(9800, true):
		_end(false, "could not start the WebSocket join")
		return
	step("join-websocket")
	var secure_host := OS.get_environment("FLAGORIA_VERIFY_WSS_HOST")
	var websocket_address := "ws://127.0.0.1:9800" if secure_host.is_empty() else secure_host
	if not await _type_address(websocket_address):
		_end(false, "could not enter the WebSocket address")
		return
	if not await _type_address("wrong", PASSWORD):
		_end(false, "could not enter the password")
		return
	var password := current_scene.get_node(PASSWORD) as LineEdit
	if not password.secret:
		_end(false, "the password field is visible in plain text")
		return
	await snapshot("masked-password")
	step("reject-password")
	await click(JOIN_BUTTON)
	if not await wait_until(
		func() -> bool:
			return _status().is_visible_in_tree() and _status().text.begins_with("Wrong password."),
		8.0
	):
		_end(false, "wrong password did not return to Join Server")
		return
	await snapshot("wrong-password")
	step("correct-password")
	if not await _type_address(PASSWORD_FIXTURE, PASSWORD):
		_end(false, "could not enter the replacement password")
		return
	local_altitude = _local_altitude()
	await click(JOIN_BUTTON)
	if not await wait_until(func() -> bool: return hero() != null, 20.0):
		_end(false, "WebSocket did not spawn a player")
		return
	if await _await_server_ground(9800, local_altitude) == "":
		return
	await snapshot("joined-websocket")
	var websocket_ok := current_scene.multiplayer.multiplayer_peer is WebSocketMultiplayerPeer
	var resolved := websocket_address if secure_host.is_empty() else "wss://" + secure_host
	var saved := SavedServers.addresses()
	if saved.is_empty() or saved[0] != resolved:
		_end(false, "the working WebSocket address was not saved")
		return
	print("join_port: saved %s" % resolved)
	_end(default_ok and invalid_ok and explicit_ok and websocket_ok)


func _check_unreachable_domain() -> bool:
	step("join an unreachable domain")
	if not await _type_address("unreachable.invalid"):
		return false
	await click(JOIN_BUTTON)
	var retry: Button = current_scene.get_node(JOIN_OVERLAY + "/Actions/Retry")
	if not await wait_until(retry.is_visible_in_tree, 15.0):
		return false
	var reason: Label = current_scene.get_node(JOIN_OVERLAY + "/Reason")
	if not reason.text.contains("WebSocket or UDP"):
		return false
	await snapshot("unreachable-domain")
	await click(JOIN_OVERLAY + "/Actions/Back")
	await click(MULTIPLAYER_BUTTON)
	return true


func _type_address(text: String, path := ADDRESS) -> bool:
	await click(path)
	var kb: Node = current_scene.get_node_or_null("CanvasLayer2/MainMenu/LetterKeyboard")
	if kb == null or not await wait_until(func() -> bool: return kb.visible, 2.0):
		return false
	await process_frame
	await process_frame
	for i in text.length():
		if text[i] == "/":
			var slash := kb.find_child("Slash", true, false) as Control
			if slash == null:
				return false
			await click(str(current_scene.get_path_to(slash)))
			continue
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = text.unicode_at(i)
		root.push_input(ev)
		await process_frame
	var ok_key: Control = kb.find_child("OK", true, false) as Control
	if ok_key == null:
		return false
	await click(str(current_scene.get_path_to(ok_key)))
	return current_scene.get_node(path).text == text


func _back_to_menu(build_text := "") -> bool:
	await click(MENU_BUTTON)
	var panel: Control = current_scene.get_node(MENU_PANEL)
	if not await wait_until(func() -> bool: return panel.is_visible_in_tree(), 5.0):
		return false
	if not build_text.is_empty():
		var build: Label = current_scene.get_node(PAUSE_ROWS + "/Version")
		var server: Label = current_scene.get_node(PAUSE_ROWS + "/ServerVersion")
		var server_text := "Server: dev (" + SERVER_COMMIT_FIXTURE + ")"
		if not build.is_visible_in_tree() or build.text != build_text:
			return false
		if not server.is_visible_in_tree() or server.text != server_text:
			return false
		await snapshot("pause-menu-versions")
	await click(MAIN_MENU_BUTTON)
	if not await wait_until(menu_root_visible, 10.0):
		return false
	await click(MULTIPLAYER_BUTTON)
	return true


func _field() -> LineEdit:
	return current_scene.get_node(ADDRESS) as LineEdit


func _status() -> Label:
	return current_scene.get_node(STATUS) as Label


func _menu() -> Control:
	return current_scene.get_node(MENU) as Control


func _server_seeds(port: int) -> Array:
	## Fixed seeds for this listen port. They are not the launch --seed fixture
	## (42 and the four seeds after it) and not a randomized local map.
	var base := port * 100
	return [base + 1, base + 2, base + 3, base + 4, base + 5]


func _seed_list(params) -> Array:
	if params == null:
		return []
	return [
		params.altitude_seed,
		params.moisture_seed,
		params.temperature_seed,
		params.items_seed,
		params.biome_seed
	]


func _seeds_text(params) -> String:
	var values := _seed_list(params)
	if values.is_empty():
		return "none"
	return "%s,%s,%s,%s,%s" % values


func _local_altitude() -> int:
	var map_gen = root.get_node_or_null("MapGen")
	if map_gen == null or map_gen.params == null:
		return -1
	return int(map_gen.params.altitude_seed)


func _write_server_map(port: int) -> String:
	var params := MapGenParams.new()
	params.ensure_seeds()
	var seeds := _server_seeds(port)
	params.altitude_seed = seeds[0]
	params.moisture_seed = seeds[1]
	params.temperature_seed = seeds[2]
	params.items_seed = seeds[3]
	params.biome_seed = seeds[4]
	var saved: Dictionary = MapSave.save_map(params, "join_port_%d" % port)
	if str(saved["error"]) != "":
		printerr("join_port: could not write the server map for %d (%s)" % [port, saved["error"]])
		return ""
	return str(saved["path"])


func _ground_count() -> int:
	var h := hero()
	if h == null or current_scene == null:
		return 0
	var map: TileMap = current_scene.get_node_or_null(WORLD_MAP)
	if map == null:
		return 0
	var cell := map.local_to_map(map.to_local(h.global_position))
	var has_sea_layer := map.get_layers_count() > SkyIslands.SEA_LAYER
	var n := 0
	for dy in range(-NEARBY_RADIUS, NEARBY_RADIUS + 1):
		for dx in range(-NEARBY_RADIUS, NEARBY_RADIUS + 1):
			var nearby_cell := cell + Vector2i(dx, dy)
			if (
				map.get_cell_source_id(0, nearby_cell) != -1
				or (
					has_sea_layer
					and map.get_cell_source_id(SkyIslands.SEA_LAYER, nearby_cell) != -1
				)
			):
				n += 1
	return n


func _params_are_server(port: int) -> bool:
	if current_scene == null:
		return false
	return _seed_list(current_scene.world_params) == _server_seeds(port)


func _server_ground_ready(port: int, local_altitude: int) -> bool:
	return (
		_params_are_server(port)
		and int(current_scene.world_params.altitude_seed) != local_altitude
		and _ground_count() == NEARBY_CELLS
	)


## "ok" on success. On failure the drive has already ended and this returns "".
func _await_server_ground(port: int, local_altitude: int) -> String:
	var params_ok := await wait_until(
		func() -> bool: return _params_are_server(port), PARAMS_TIMEOUT_S
	)
	if not params_ok:
		_end(
			false,
			(
				"server map params did not arrive for port %d within %ss (world_params=%s local_altitude=%s)"
				% [
					port,
					PARAMS_TIMEOUT_S,
					_seeds_text(current_scene.world_params if current_scene else null),
					local_altitude
				]
			)
		)
		return ""
	# receive_map_params applies the server map and clears tiles in that call.
	# Cells counted after this wait were drawn from those params, not from the
	# client's earlier local chunk.
	var ground_ok := await wait_until(
		func() -> bool: return _params_are_server(port) and _ground_count() == NEARBY_CELLS,
		GROUND_TIMEOUT_S
	)
	var ground := _ground_count()
	if not ground_ok:
		_end(
			false,
			(
				"nearby ground did not draw after server params for port %d within %ss (ground=%d/%d world_params=%s)"
				% [
					port,
					GROUND_TIMEOUT_S,
					ground,
					NEARBY_CELLS,
					_seeds_text(current_scene.world_params if current_scene else null)
				]
			)
		)
		return ""
	if int(current_scene.world_params.altitude_seed) == local_altitude:
		_end(
			false,
			(
				"joined map altitude %s matches the client local fixture on port %d"
				% [local_altitude, port]
			)
		)
		return ""
	print(
		(
			"join_port: ready port=%d host=%s field='%s' players=%s seeds=%s local_altitude=%s ground=%d/%d"
			% [
				current_scene._join_port,
				current_scene._join_host,
				_field().text,
				_player_names(),
				_seeds_text(current_scene.world_params),
				local_altitude,
				ground,
				NEARBY_CELLS
			]
		)
	)
	return "ok"


func _player_names() -> String:
	var names: PackedStringArray = []
	for child in current_scene.get_node("World").get_children():
		if str(child.name).is_valid_int():
			names.append(str(child.name))
	return ",".join(names)


func _start_server(port: int, websocket := false) -> bool:
	var protocol := "tcp" if websocket else "udp"
	if _port_bound(port, protocol):
		printerr("join_port: %s %d is already in use" % [protocol, port])
		return false
	var params_path := _write_server_map(port)
	if params_path == "":
		return false
	var previous := OS.get_environment("FLAGORIA_SERVER_TRANSPORT")
	var previous_password := OS.get_environment("FLAGORIA_SERVER_PASSWORD")
	var previous_commit := OS.get_environment("FLAGORIA_BUILD_COMMIT")
	OS.set_environment("FLAGORIA_BUILD_COMMIT", SERVER_COMMIT_FIXTURE)
	OS.set_environment("FLAGORIA_SERVER_PASSWORD", PASSWORD_FIXTURE if websocket else "")
	var previous_invite := OS.get_environment("FLAGORIA_SERVER_REQUIRE_INVITE")
	OS.set_environment("FLAGORIA_SERVER_TRANSPORT", "websocket" if websocket else "enet")
	OS.set_environment("FLAGORIA_SERVER_REQUIRE_INVITE", "0")
	var pid := (
		OS
		. create_process(
			OS.get_executable_path(),
			[
				"--headless",
				"--path",
				ProjectSettings.globalize_path("res://"),
				"--",
				"--server",
				"--port=%d" % port,
				"--params=%s" % params_path,
			]
		)
	)
	OS.set_environment("FLAGORIA_SERVER_TRANSPORT", previous)
	OS.set_environment("FLAGORIA_SERVER_PASSWORD", previous_password)
	OS.set_environment("FLAGORIA_BUILD_COMMIT", previous_commit)
	OS.set_environment("FLAGORIA_SERVER_REQUIRE_INVITE", previous_invite)
	if pid <= 0:
		printerr("join_port: could not start the server on %d" % port)
		return false
	_pids.append(pid)
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if not OS.is_process_running(pid):
			printerr("join_port: server on %d exited before it listened" % port)
			return false
		if _port_bound(port, protocol):
			print("join_port: listening %d" % port)
			return true
		await process_frame
	printerr("join_port: server on %d never listened" % port)
	return false


func _port_bound(port: int, protocol: String) -> bool:
	# /proc socket tables are not regular files, so FileAccess reads them empty.
	var needle := "^ +[0-9]+: [0-9A-F]+:%04X [0-9A-F]+:0000 " % port
	return (
		OS.execute("grep", ["-Eq", needle, "/proc/net/" + protocol, "/proc/net/" + protocol + "6"])
		== 0
	)


func _stop_servers() -> void:
	for pid in _pids:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
	_pids.clear()


func _end(ok: bool, why := "") -> void:
	if why != "":
		printerr("join_port: " + why)
	_stop_servers()
	done(ok)
