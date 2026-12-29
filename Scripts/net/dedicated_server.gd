extends RefCounted

const AUTOSAVE_SECONDS := 60.0

var save_path := ""
var _until_save := AUTOSAVE_SECONDS
var _quit_path := ""
var _stopping := false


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
