extends RefCounted
## Moves test fixture resources onto the host ledger for a local peer run.


static func credit_path(directory: String, peer_id: int) -> String:
	return directory.path_join("fixture-credit-%d" % peer_id)


static func apply_pending(main: Node, directory: String) -> void:
	if not is_instance_valid(main) or not main.multiplayer.is_server():
		return
	var inventory: Inventory = main.get_node("Inventory")
	for peer_id in main.multiplayer.get_peers():
		var path := credit_path(directory, peer_id)
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var credit := Vector2i(file.get_32(), file.get_32())
		file.close()
		inventory.record_peer_credit(peer_id, credit)
		DirAccess.remove_absolute(path)
