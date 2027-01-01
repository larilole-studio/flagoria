extends RefCounted

const AUTOSAVE_SECONDS := 60.0
const HEADLESS_PROCESS_FPS := 60
const BenchmarkMetrics := preload("res://Scripts/net/dedicated_benchmark_metrics.gd")
const WebSocketServerPeer := preload("res://Scripts/net/websocket_server_peer.gd")
const MAX_AUTHENTICATING := 4
const MAX_REMOTE_CONNECTIONS := MapGenParams.MAX_STARTING_PLAYERS + MAX_AUTHENTICATING
const WEBSOCKET_HANDSHAKE_SECONDS := 3.0
const DEFAULT_RESERVATION_SECONDS := 300
const MAX_RESERVATION_SECONDS := 86400

var save_path := ""
var _until_save := AUTOSAVE_SECONDS
var _quit_path := ""
var _stopping := false
var _benchmark_metrics: BenchmarkMetrics


func boot(
	game: Node, port: int, params: MapGenParams, saved_world: WorldSave, fresh_world: bool
) -> Error:
	var transport := OS.get_environment("FLAGORIA_SERVER_TRANSPORT")
	if transport not in ["", "enet", "websocket"]:
		push_error("dedicated server: FLAGORIA_SERVER_TRANSPORT must be enet or websocket")
		return ERR_INVALID_PARAMETER
	var invite_setting := OS.get_environment("FLAGORIA_SERVER_REQUIRE_INVITE")
	if invite_setting not in ["", "0", "1"]:
		push_error("dedicated server: FLAGORIA_SERVER_REQUIRE_INVITE must be 0 or 1")
		return ERR_INVALID_PARAMETER
	game.get_node("PlayerSessions/PlayerInvites").require_invite = invite_setting != "0"
	var websocket := transport == "websocket"
	var protocol := "WebSocket" if websocket else "UDP"
	var reservation := OS.get_environment("FLAGORIA_SEAT_RESERVATION_SECONDS")
	var reserve_seconds := DEFAULT_RESERVATION_SECONDS
	if not reservation.is_empty():
		reserve_seconds = reservation.to_int()
		if (
			not reservation.is_valid_int()
			or reserve_seconds < 0
			or reserve_seconds > MAX_RESERVATION_SECONDS
		):
			push_error(
				(
					"dedicated server: FLAGORIA_SEAT_RESERVATION_SECONDS must be an integer from 0 to %d"
					% MAX_RESERVATION_SECONDS
				)
			)
			return ERR_INVALID_PARAMETER
	game.get_node("CanvasLayer2/MainMenu").hide()
	game.get_node("/root/MusicPlayer").stop(0.0)
	_disable_client_presentation(game)
	var err := open_world(
		game,
		params if params != null else MapGen.params,
		port,
		saved_world,
		fresh_world,
		websocket,
		OS.get_environment("FLAGORIA_SERVER_PASSWORD"),
		reserve_seconds
	)
	if err != OK:
		push_error(
			"dedicated server: cannot listen on %s port %s (error %s)" % [protocol, port, err]
		)
		return err
	if DisplayServer.get_name() == "headless" and Engine.max_fps == 0:
		Engine.max_fps = HEADLESS_PROCESS_FPS
	game.get_node("World/worldMap").resolve_player_spawn()
	start()
	if OS.get_environment("FLAGORIA_BENCHMARK") == "1":
		_benchmark_metrics = BenchmarkMetrics.new()
		if websocket:
			game.session_peer.packet_sent.connect(_benchmark_metrics.motion.record)
		game.get_tree().physics_frame.connect(_benchmark_metrics.begin_tick.bind(game))
	print("Dedicated server listening on %s port %s" % [protocol, port])
	return OK


func _disable_client_presentation(game: Node) -> void:
	game.get_node("CanvasLayer1/MapChart").set_physics_process(false)
	game.get_node("CanvasLayer1/ParchmentMap").set_process(false)
	(game.get_node("World/BombThrows") as BombThrows).presentation = false
	(game.get_node("World/Cities") as Cities).presentation = false


static func run_params_preflight(args: PackedStringArray, tree: SceneTree) -> bool:
	for arg in args:
		if arg.begins_with("--check-params="):
			tree.quit(_check_params(arg.trim_prefix("--check-params=")))
			return true
	return false


static func _check_params(path: String) -> int:
	var loaded := WorldPersistence.load_server_input(PackedStringArray(["--params=" + path]))
	var error: String = loaded["error"]
	var params: MapGenParams = loaded["params"]
	var max_players := MapGenParams.MAX_STARTING_PLAYERS
	if error.is_empty() and (params.starting_players < 1 or params.starting_players > max_players):
		error = "starting_players must be from 1 to %d" % max_players
	if not error.is_empty():
		printerr("Dedicated params preflight failed: " + error)
		return 1
	var seed := params.altitude_seed
	var players := params.starting_players
	print("Dedicated params OK: seed %s, starting players %s" % [seed, players])
	return 0


static func save_name_from_args(args: PackedStringArray, default_name: String) -> String:
	var name := default_name
	for arg in args:
		if arg.begins_with("--save-as="):
			name = arg.trim_prefix("--save-as=")
	return name


static func open_world(
	game: Node,
	params: MapGenParams,
	port: int,
	saved_world: WorldSave = null,
	fresh_world := false,
	websocket := false,
	password := "",
	reserve_seconds := -1
) -> Error:
	var err: Error = game.listen_server(port, websocket, password, reserve_seconds)
	if err != OK:
		return err
	game.prepare_world(params, false, saved_world, fresh_world)
	game.spawn_mobs()
	return OK


static func listen(port: int, websocket: bool, limited: bool) -> Dictionary:
	if websocket:
		var bind_address := OS.get_environment("FLAGORIA_WEBSOCKET_BIND")
		var peer := WebSocketMultiplayerPeer.new()
		if limited:
			peer.handshake_timeout = WEBSOCKET_HANDSHAKE_SECONDS
		var error := peer.create_server(port, bind_address if not bind_address.is_empty() else "*")
		return {"peer": WebSocketServerPeer.new(peer) if error == OK else null, "error": error}
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, MAX_REMOTE_CONNECTIONS if limited else 32)
	return {"peer": peer, "error": error}


func start() -> void:
	_quit_path = "/tmp/flagoria-server-quit-%d" % OS.get_process_id()
	var status := GDExtensionManager.load_extension(
		"res://addons/server_shutdown/server_shutdown.gdextension"
	)
	if (
		status != GDExtensionManager.LOAD_STATUS_OK
		and status != GDExtensionManager.LOAD_STATUS_ALREADY_LOADED
	):
		push_error("dedicated server: SIGTERM helper failed to load (status %s)" % status)


func service(game: Node, delta: float) -> void:
	if _quit_path.is_empty() or _stopping:
		return
	if FileAccess.file_exists(_quit_path):
		var handle := FileAccess.open(_quit_path, FileAccess.READ)
		if handle != null and handle.get_length() > 0:
			_shutdown(game)
			return
	if save_path.is_empty():
		return
	_until_save -= delta
	if _until_save <= 0.0:
		_until_save = AUTOSAVE_SECONDS
		_save(game)


func _save(game: Node) -> int:
	var saved: Dictionary = game.save_world(game.save_name, save_path)
	if saved["error"] != "":
		push_error("dedicated server: " + saved["error"])
		return 1
	return 0


func _shutdown(game: Node) -> void:
	_stopping = true
	var exit_code := 0
	if not save_path.is_empty() or not game.save_name.is_empty():
		exit_code = _save(game)
	game.session_peer.close()
	game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	print("Dedicated server stopped.")
	var tree := game.get_tree()
	tree.create_timer(0.2).timeout.connect(func() -> void: tree.quit(exit_code))
