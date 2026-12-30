extends RefCounted

const JoinAddress = preload("res://Scripts/net/join_address.gd")


static func _on_join_button_pressed(menu: PanelContainer):
	var address: String = menu.address_entry.text
	if address.strip_edges().is_empty():
		menu.show_address_error(JoinAddress.ERROR_EMPTY)
		return
	var parsed: Dictionary = JoinAddress.parse(address)
	if not parsed["ok"]:
		menu.show_address_error(str(parsed["error"]))
		return
	menu.emit_signal("new_player_joined", int(parsed["port"]))


static func show_address_error(menu: PanelContainer, message: String) -> void:
	menu.ux_layer.hide()
	menu.show_multiplayer()
	menu.join_status.text = message
	menu.join_status.visible = true
	menu.get_node("/root/MusicPlayer").play(menu.get_node("/root/MusicPlayer").MENU_TRACK)
