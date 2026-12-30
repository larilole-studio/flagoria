extends RefCounted

const AUTOSAVE_SECONDS := 60.0

var save_path := ""
var _until_save := AUTOSAVE_SECONDS
var _quit_path := ""
var _stopping := false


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
	game.get_node("PlayerSessions").require_invite = invite_setting == "1"
	var websocket := transport == "websocket"
	var protocol := "WebSocket" if websocket else "UDP"
	game.get_node("CanvasLayer2/MainMenu").hide()
	game.get_node("/root/MusicPlayer").stop(0.0)
	var err: Error = game.setup_server(
		params if params != null else MapGen.params,
		port,
		false,
		saved_world,
		fresh_world,
		websocket
	)
	if err != OK:
		push_error(
			"dedicated server: cannot listen on %s port %s (error %s)" % [protocol, port, err]
		)
		return err
	game.get_node("World/worldMap").resolve_player_spawn()
	start()
	print("Dedicated server listening on %s port %s" % [protocol, port])
	return OK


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
