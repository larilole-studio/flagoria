extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("release join probe requires a WebSocket URL and build tag")
		quit(1)
		return
	var tag := args[1]
	ProjectSettings.set_setting("application/config/version", tag)
	if change_scene_to_file("res://flagoria_main.tscn") != OK:
		printerr("release join probe could not load the game")
		quit(1)
		return
	await scene_changed
	var game = current_scene
	var menu = game.get_node("CanvasLayer2/MainMenu")
	var pause_menu = game.get_node("CanvasLayer1/InGameMenu")
	game.address_entry.text = args[0]
	game.add_player_joined()
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		var peer_id: int = game.multiplayer.get_unique_id()
		if (
			peer_id > 1
			and menu.ux_layer.visible
			and game.world_params != null
			and game.has_node("World/%d" % peer_id)
		):
			var reported: String = pause_menu.server_version_label.text
			if not reported.begins_with("Server: " + tag + " (") or not reported.ends_with(")"):
				printerr("release join probe expected %s, got %s" % [tag, reported])
				quit(1)
				return
			print("Release join preflight admitted build %s to the world" % tag)
			quit(0)
			return
		await process_frame
	printerr("release join probe did not enter the world with build %s" % tag)
	quit(1)
