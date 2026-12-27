extends "res://tests/helpers/test_helpers.gd"

const CASTLE := Vector2i(24, -50)
const BARRACKS := Vector2i(19, -59)


func _test_structure_armour_sync() -> int:
	var port := _free_udp_port()
	var host_peer := ENetMultiplayerPeer.new()
	var joiner_peer := ENetMultiplayerPeer.new()
	if (
		port == 0
		or host_peer.create_server(port, 1) != OK
		or joiner_peer.create_client("127.0.0.1", port) != OK
	):
		return 1
	var host := mount_main_scene()
	var joiner := mount_main_scene()
	var server := SceneMultiplayer.new()
	var client := SceneMultiplayer.new()
	set_multiplayer(server, host.get_path())
	set_multiplayer(client, joiner.get_path())
	var connected: Array[int] = []
	server.peer_connected.connect(func(peer: int) -> void: connected.append(peer))
	server.multiplayer_peer = host_peer
	client.multiplayer_peer = joiner_peer

	var synced := false
	if await wait_until(func() -> bool: return connected.size() == 1, 5000):
		synced = await _upgrade_both(host, joiner, connected[0])
	joiner_peer.close()
	host_peer.close()
	set_multiplayer(null, joiner.get_path())
	set_multiplayer(null, host.get_path())
	joiner.queue_free()
	host.queue_free()
	await process_frame
	if not synced:
		printerr("FAIL structure armour: levels, connected-peer art, shield heart or debit")
	return 0 if synced else 1


func _upgrade_both(host: Node, joiner: Node, buyer: int) -> bool:
	var rows := [["castle", buyer, CASTLE, 0, 1], ["barracks", buyer, BARRACKS, 1, 2]]
	for scene in [host, joiner]:
		var map: TileMap = scene.get_node("World/worldMap")
		map.apply_map_params(_spawn_params(11, 0.003))
		map.replace_structures(rows)
		var body := CharacterBody2D.new()
		body.name = str(buyer)
		var health := PlayerHealth.new()
		health.name = "Health"
		body.add_child(health)
		scene.get_node("World").add_child(body)
	var host_map: TileMap = host.get_node("World/worldMap")
	var joiner_map: TileMap = joiner.get_node("World/worldMap")
	var funds := Vector2i(70, 50)
	var host_inventory: Inventory = host.get_node("Inventory")
	var joiner_inventory: Inventory = joiner.get_node("Inventory")
	host_inventory.set_peer_balance(buyer, funds)
	joiner_inventory.restore_balance(funds)
	var body := host.get_node("World/%d" % buyer) as CharacterBody2D
	var host_requests := host.get_node("World/ProductionUpgrades")
	var joiner_requests := joiner.get_node("World/ProductionUpgrades")
	for id in [1, 2]:
		var cell := CASTLE if id == 1 else BARRACKS
		body.global_position = host_map.to_global(host_map.map_to_local(cell + Vector2i.DOWN))
		if host_requests.host_forge(id, buyer):
			return false
		joiner_requests.upgrade(id)
		if not await wait_until(
			func() -> bool:
				return joiner_map.structure_placement_at(cell).get("upgrade_level") == 1,
			5000
		):
			return false
	var joiner_health := joiner.get_node("World/%d/Health" % buyer) as PlayerHealth
	joiner_requests.forge(2)
	return (
		await wait_until(
			func() -> bool:
				return (
					joiner_health.armour == 2
					and BuildCosts.balance(joiner_inventory) == Vector2i.ZERO
				),
			5000
		)
		and host_inventory.peer_balance(buyer) == Vector2i.ZERO
		and host_map.structures_for_sync(true) == joiner_map.structures_for_sync(true)
		and joiner_map.get_children().any(_is_armoured_barracks)
	)


func _is_armoured_barracks(node: Node) -> bool:
	return (
		node is Sprite2D
		and node.texture != null
		and node.texture.resource_path.ends_with("/barracks_armour_red.png")
	)
