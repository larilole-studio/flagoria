extends RefCounted
## Handles menu transitions for hosting, joining and connection feedback.

const JoinAddress = preload("res://Scripts/net/join_address.gd")


static func _on_new_world_pressed(menu: PanelContainer) -> void:
	## A new match, even if a save was loaded and not hosted yet.
	menu.get_node("/root/MapGen").clear_loaded_world()
	menu.get_node("/root/Flagoria").save_name = ""
	menu._on_host_button_pressed()


static func _on_host_button_pressed(menu: PanelContainer):
	## Host the loaded world when there is one. Otherwise start a new match
	## in its own save file.
	var map_gen = menu.get_node("/root/MapGen")
	var game = menu.get_node("/root/Flagoria")
	if not map_gen.has_loaded_world():
		game.get_node("PlayerSessions").set_host_name(menu.host_name_entry().text)
		var menu_script: GDScript = load("res://Scripts/shell/ingame_menu.gd")
		game.save_name = menu_script.unused_save_name(
			menu_script.auto_save_name(Time.get_datetime_dict_from_system())
		)
	menu._begin_host()


static func _begin_host(menu: PanelContainer) -> void:
	menu.letter_keyboard.close()
	var map_gen = menu.get_node("/root/MapGen")
	var game = menu.get_node("/root/Flagoria")
	var draft: MapGenParams = map_gen.params
	var is_new: bool = not map_gen.has_loaded_world()
	if is_new:
		map_gen.save_to_disk()
	var err: Error = game.setup_server(draft, game.host_port, true, null, is_new)
	map_gen.params = draft
	if err != OK:
		menu.show_host_failed("Could not host on UDP port %d." % game.host_port)
		return

	var sessions := game.get_node("PlayerSessions") as Node
	var name: String = menu.host_name_entry().text.strip_edges()
	if menu.is_self_host() and not name.is_empty():
		sessions.set_host_name(name)
	sessions.choose_initial_appearance(1, menu.host_appearance())
	menu.get_node("/root/MusicPlayer").play(menu.get_node("/root/MusicPlayer").GAME_TRACK)
	if menu.is_self_host():
		menu.show_hosting(game.host_port)
	else:
		menu.continue_hosting()
	menu.emit_signal("new_player_added", menu.multiplayer.get_unique_id())


static func _on_join_button_pressed(menu: PanelContainer):
	var address: String = menu.address_entry.text
	if address.strip_edges().is_empty():
		menu.show_address_error(JoinAddress.ERROR_EMPTY)
		return
	var parsed: Dictionary = JoinAddress.parse(address)
	if not parsed["ok"]:
		# Stay on the menu. A bad address never opens an ENet client.
		menu.show_address_error(str(parsed["error"]))
		return
	menu.join_status.visible = false
	menu.join_status.text = ""
	menu.close_for_match()
	menu.ux_layer.show()
	menu.get_node("/root/MusicPlayer").play(menu.get_node("/root/MusicPlayer").GAME_TRACK)
	menu.emit_signal("new_player_joined", int(parsed["port"]))


static func show_join_failed(menu: PanelContainer, address: String) -> void:
	## Bring the main menu back after a join that never connected (#348).
	## Message copy is fixed in the issue: "Could not join <address>".
	_show_status(menu, "Could not join %s" % address)


static func show_address_error(menu: PanelContainer, message: String) -> void:
	## A typed address that Join will not dial. Shown at once, with no
	## connection attempt. The address field is left as typed.
	_show_status(menu, message)


static func _show_status(menu: PanelContainer, message: String) -> void:
	menu.ux_layer.hide()
	menu.show_multiplayer()
	menu.join_status.text = message
	menu.join_status.visible = true
	menu.get_node("/root/MusicPlayer").play(menu.get_node("/root/MusicPlayer").MENU_TRACK)
