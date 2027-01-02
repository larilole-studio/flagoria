extends "res://tests/helpers/test_helpers.gd"

const DedicatedWorld := preload("res://Scripts/net/dedicated_server.gd")

const WorldChunks := preload("res://Scripts/world/world_chunks.gd")
const JOINER_SITE := Vector2i(20, -56)
const HOST_SITE := Vector2i(24, -50)


func _test_mine_production_sync() -> int:
	var port := _free_udp_port()
	var server_peer := ENetMultiplayerPeer.new()
	var client_peer := ENetMultiplayerPeer.new()
	if (
		port == 0
		or server_peer.create_server(port, 1) != OK
		or client_peer.create_client("127.0.0.1", port) != OK
	):
		printerr("FAIL mine production: could not start peers")
		return 1

	var host := mount_main_scene()
	host.name = "MineProductionHost"
	var joiner := mount_main_scene()
	var server := SceneMultiplayer.new()
	var client := SceneMultiplayer.new()
	set_multiplayer(server, host.get_path())
	set_multiplayer(client, joiner.get_path())
	server.multiplayer_peer = server_peer
	client.multiplayer_peer = client_peer

	var ok := false
	if await _client_connected(server, client_peer):
		ok = await _check_owner_delivery(host, joiner, client.get_unique_id(), server, client_peer)
	client_peer.close()
	server_peer.close()
	set_multiplayer(null, joiner.get_path())
	set_multiplayer(null, host.get_path())
	joiner.queue_free()
	host.queue_free()
	await process_frame
	if not ok:
		printerr("FAIL mine production: authority, owner delivery or disconnect")
	return 0 if ok else 1


func _check_owner_delivery(
	host: Node,
	joiner: Node,
	joiner_id: int,
	server: SceneMultiplayer,
	client_peer: ENetMultiplayerPeer
) -> bool:
	var host_requests: StructureRequests = host.get_node("World/StructureRequests")
	var joiner_requests: StructureRequests = joiner.get_node("World/StructureRequests")
	var host_map := host_requests.map
	var joiner_map := joiner_requests.map
	var params := _spawn_params(11, 0.003)
	for map in [host_map, joiner_map]:
		map.set_process(false)
		map.apply_map_params(params)

	var host_inventory := host_requests.inventory
	var joiner_inventory := joiner_requests.inventory
	host_inventory.add(Inventory.WOOD, 15)
	joiner_inventory.add(Inventory.WOOD, 17)
	_add_body(host_requests, 1, HOST_SITE)
	_add_body(host_requests, joiner_id, JOINER_SITE)
	if not _buy_joiner_mine(host_requests, joiner_id):
		return false
	WorldChunks.advance_time(host_map, 15.0)
	if (
		not host_requests.host_place(BuildCosts.MINE, [HOST_SITE], 1)
		or not await wait_until(
			func() -> bool: return not joiner_map.structure_placement_at(HOST_SITE).is_empty(), 5000
		)
	):
		return false

	var host_producers := host.get_node("World/ProductionUpgrades") as ProductionUpgrades
	var joiner_producers := joiner.get_node("World/ProductionUpgrades") as ProductionUpgrades
	WorldChunks.advance_time(joiner_map, 120.0)
	var client_stone := joiner_inventory.count_of(Inventory.STONE)
	WorldChunks.advance_time(host_map, 15.0)
	if (
		client_stone != 0
		or not await wait_until(
			func() -> bool: return joiner_producers.stockpile_for(joiner_id).y == 4, 5000
		)
		or host_inventory.count_of(Inventory.STONE) != 0
	):
		return false
	WorldChunks.advance_time(host_map, 15.0)
	var host_id: int = host_map.structure_placement_at(HOST_SITE)["id"]
	var host_collected := host_producers.host_collect_production(host_id, 1)
	var host_paid := host_collected and host_inventory.count_of(Inventory.STONE) == 4
	WorldChunks.advance_time(host_map, 28800.0)
	if (
		host_producers.stockpile_for(1) != Vector2i(0, 80)
		or host_producers.stockpile_for(joiner_id) != Vector2i(0, 80)
		or not await wait_until(
			func() -> bool: return joiner_producers.stockpile_for(joiner_id) == Vector2i(0, 80),
			5000
		)
	):
		return false
	joiner.process_mode = Node.PROCESS_MODE_DISABLED
	client_peer.disconnect_peer(1)
	if (
		not host_paid
		or not await wait_until(func() -> bool: return server.get_peers().is_empty(), 5000)
	):
		return false
	WorldChunks.advance_time(host_map, 15.0)
	return (
		host_inventory.count_of(Inventory.STONE) == 4
		and joiner_inventory.count_of(Inventory.STONE) == 0
		and host_producers.stockpile_for(joiner_id) == Vector2i(0, 80)
		and host_producers.stockpile_for(1) == Vector2i(0, 80)
	)


func _buy_joiner_mine(requests: StructureRequests, joiner_id: int) -> bool:
	if requests.host_place(BuildCosts.MINE, [JOINER_SITE], joiner_id):
		printerr("mine production: empty ledger approved a purchase")
		return false
	requests.inventory.set_peer_balance(joiner_id, Vector2i(17, 0))
	if (
		not requests.host_place(BuildCosts.MINE, [JOINER_SITE], joiner_id)
		or requests.inventory.peer_balance(joiner_id) != Vector2i(2, 0)
	):
		printerr("mine production: funded ledger did not approve and debit the purchase")
		return false
	return true


func _add_body(requests: StructureRequests, peer: int, site: Vector2i) -> void:
	var body := Node2D.new()
	body.name = str(peer)
	requests.world.add_child(body)
	body.global_position = requests.interaction.cell_center(site)


func _test_client_production_chains_late_join() -> int:
	var host := mount_main_scene()
	var client := mount_main_scene()
	var late := mount_main_scene()
	host.name = "Flagoria"
	for scene in [host, client, late]:
		set_multiplayer(SceneMultiplayer.new(), scene.get_path())
		scene.get_node("World/worldMap").set_process(false)
	var port := _free_udp_port()
	var ok: bool = (
		port != 0
		and DedicatedWorld.open_world(host, _spawn_params(11, 0.003), port) == OK
		and await _join_production_world(host, client, port)
		and await _check_production_chains(host, client, late, port)
	)
	for scene in [late, client, host]:
		var path: NodePath = scene.get_path()
		var peer: MultiplayerPeer = scene.multiplayer.multiplayer_peer
		if peer != null:
			peer.close()
		scene.queue_free()
		await process_frame
		set_multiplayer(null, path)
	return 0 if ok else 1


func _join_production_world(host: Node, client: Node, port: int) -> bool:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client("127.0.0.1", port) != OK:
		return false
	client.get_node("PlayerSessions").configure_client("127.0.0.1", port)
	client.multiplayer.multiplayer_peer = peer
	return await wait_until(
		func() -> bool:
			return (
				peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
				and peer.get_unique_id() in host.multiplayer.get_peers()
				and client.world_params != null
				and client.has_node("World/%d" % peer.get_unique_id())
			),
		5000
	)


func _check_production_chains(host: Node, client: Node, late: Node, port: int) -> bool:
	var host_requests: StructureRequests = host.get_node("World/StructureRequests")
	var requests: StructureRequests = client.get_node("World/StructureRequests")
	var sites: Array[Vector2i] = [JOINER_SITE, Vector2i(31, -60)]
	if (
		not await _place_client_chains(host_requests, requests, sites)
		or not await _upgrade_client_chains(host_requests, requests, sites)
	):
		return false
	var map := host_requests.map

	var late_requests: StructureRequests = late.get_node("World/StructureRequests")
	var replicas := [host_requests, requests, late_requests]
	if not _chain_balances(replicas, Vector2i(2, 1)):
		printerr("production chains: starting balances differ after placement")
		return false
	WorldChunks.advance_time(map, 24.0)
	if not await wait_until(_chain_phase.bind(replicas.slice(0, 2), sites, 24.0), 5000):
		printerr("production chains: live replica must show 24 seconds and active art")
		return false
	if (
		not await _join_production_world(host, late, port)
		or not await wait_until(_chain_phase.bind(replicas, sites, 24.0), 5000)
		or not _chain_balances(replicas, Vector2i(2, 1))
	):
		printerr("production chains: late replica must join at 24 seconds with no output")
		return false

	for site in sites:
		if late_requests.map.structure_placement_at(site).get("upgrade_level") != 10:
			printerr("production chains: late replica lost the upgrade count at ", site)
			return false

	return (
		await _finish_production_chains(replicas, sites)
		and await _check_buyer_rejoin(host, client, port)
	)


func _check_buyer_rejoin(host: Node, client: Node, port: int) -> bool:
	if client.has_node("CanvasLayer1/AwaySummary"):
		printerr("mine production: first join showed a return summary")
		return false
	var original_peer := client.multiplayer.get_unique_id()
	client.process_mode = Node.PROCESS_MODE_DISABLED
	client.multiplayer.multiplayer_peer.disconnect_peer(1)
	if not await wait_until(
		func() -> bool: return original_peer not in host.multiplayer.get_peers(), 5000
	):
		printerr("mine production: buyer did not disconnect")
		return false
	var site := Vector2i(31, -60)
	var map: TileMap = host.get_node("World/worldMap")
	var dormant_owner: int = map.structure_placement_at(site)["owner"]
	var mill_id: int = map.structure_placement_at(site)["id"]
	var buildings: BuildingHealth = host.get_node("World/BuildingHealth")
	if not buildings.host_damage(mill_id, 3, 1):
		printerr("mine production: no offline damage at the sawmill")
		return false
	var producers := host.get_node("World/ProductionUpgrades") as ProductionUpgrades
	if producers.stockpile_for(dormant_owner) != Vector2i(66, 44):
		printerr("mine production: pending output did not follow the dormant owner")
		return false
	WorldChunks.advance_time(map, 28800.0)
	if producers.stockpile_for(dormant_owner) != Vector2i(120, 80):
		printerr("mine production: dormant owner did not reach the cap")
		return false
	var returning := mount_main_scene()
	var path := returning.get_path()
	set_multiplayer(SceneMultiplayer.new(), path)
	returning.get_node("World/worldMap").set_process(false)
	var inventory: Inventory = returning.get_node("Inventory")
	var host_inventory: Inventory = host.get_node("Inventory")
	var ok := (
		await _join_production_world(host, returning, port)
		and await wait_until(
			func() -> bool:
				return (
					BuildCosts.balance(inventory) == Vector2i(122, 81)
					and _shows_away_report(returning)
				),
			5000
		)
		and host_inventory.peer_balance(returning.multiplayer.get_unique_id()) == Vector2i(122, 81)
	)
	returning.process_mode = Node.PROCESS_MODE_DISABLED
	var peer := returning.multiplayer.multiplayer_peer
	if peer != null:
		peer.close()
	returning.queue_free()
	await process_frame
	set_multiplayer(null, path)
	if not ok:
		printerr("mine production: buyer rejoined with the wrong ledger balance or report")
	return ok


func _shows_away_report(scene: Node) -> bool:
	var summary := scene.get_node_or_null("CanvasLayer1/AwaySummary") as AwaySummaryPopup
	if summary == null:
		return false
	var production := summary.find_child("AwayProduction", true, false) as RichTextLabel
	var damage := summary.find_child("AwayDamage", true, false) as Label
	return (
		production != null
		and damage != null
		and "120" in production.get_parsed_text()
		and "80" in production.get_parsed_text()
		and "Sawmill 3 HP" in damage.text
	)


func _finish_production_chains(replicas: Array, sites: Array[Vector2i]) -> bool:
	var map: TileMap = replicas[0].map
	for replica: StructureRequests in replicas.slice(1):
		WorldChunks.advance_time(replica.map, 120.0)
	if not _chain_phase(replicas, sites, 24.0) or not _chain_balances(replicas, Vector2i(2, 1)):
		printerr("production chains: client clocks changed phase or granted output")
		return false
	WorldChunks.advance_time(map, 5.5)
	if (
		not await wait_until(_chain_phase.bind(replicas, sites, 29.5), 5000)
		or not _chain_balances(replicas, Vector2i(2, 1))
	):
		printerr("production chains: output arrived before the cycle completed or phase stalled")
		return false
	WorldChunks.advance_time(map, 0.5)
	var paid := await wait_until(
		func() -> bool:
			return (
				_chain_phase(replicas, sites, 0.0)
				and _chain_balances(replicas, Vector2i(2, 1))
				and (
					replicas[1].world.get_node("ProductionUpgrades").stockpile_for(
						replicas[1].multiplayer.get_unique_id()
					)
					== Vector2i(66, 44)
				)
			),
		5000
	)
	if not paid:
		printerr("production chains: cycle must reset and pay only the client owner")
	return paid


func _place_client_chains(
	host_requests: StructureRequests, requests: StructureRequests, sites: Array[Vector2i]
) -> bool:
	var builder := host_requests.world.get_node(str(requests.multiplayer.get_unique_id())) as Node2D
	var local := requests.world.get_node(str(builder.name)) as Node2D
	local.set_physics_process(false)
	var map := host_requests.map
	var saw_site := sites[1]
	map.generate_chunk(map.map_to_local(saw_site))
	map.set_cell(1, saw_site + Vector2i.DOWN, TileCatalog.SOURCE_ID, TileCatalog.TREE)
	host_requests.inventory.set_peer_balance(int(str(builder.name)), Vector2i(17, 9))
	requests.inventory.restore_balance(Vector2i(17, 9))
	for i in sites.size():
		var site := sites[i]
		var kind: StringName = [BuildCosts.MINE, BuildCosts.SAWMILL][i]
		var point := host_requests.interaction.cell_center(site + Vector2i(0, -3))
		local.global_position = point
		if not await wait_until(func() -> bool: return builder.global_position == point, 5000):
			printerr("production chains: client position did not replicate for ", kind)
			return false
		if (
			not requests.place(kind, [site])
			or not await wait_until(
				func() -> bool: return not requests.map.structure_placement_at(site).is_empty(),
				5000
			)
			or requests.map.structure_placement_at(site).get("owner") != int(str(builder.name))
		):
			printerr("production chains: client placement failed for ", kind)
			return false
	return true


func _upgrade_client_chains(
	host: StructureRequests, client: StructureRequests, sites: Array[Vector2i]
) -> bool:
	var buyer := client.multiplayer.get_unique_id()
	var builder := host.world.get_node(str(buyer)) as Node2D
	var local := client.world.get_node(str(buyer)) as Node2D
	var funds := Vector2i(2252, 1151)
	host.inventory.set_peer_balance(buyer, funds)
	client.inventory.restore_balance(funds)
	var upgrades := client.world.get_node("ProductionUpgrades")
	for site in sites:
		var point := host.interaction.cell_center(site + Vector2i(0, -3))
		local.global_position = point
		if not await wait_until(func() -> bool: return builder.global_position == point, 5000):
			return false
		var id: int = client.map.structure_placement_at(site)["id"]
		for count in range(1, 11):
			upgrades.upgrade(id)
			if not await wait_until(
				func() -> bool:
					return client.map.structure_placement_at(site).get("upgrade_level") == count,
				5000
			):
				printerr("production chains: upgrade did not replicate at ", site, " count ", count)
				return false
	return (
		host.map.structures_for_sync(true) == client.map.structures_for_sync(true)
		and host.inventory.peer_balance(buyer) == Vector2i(2, 1)
	)


func _chain_phase(peers: Array, sites: Array[Vector2i], elapsed: float) -> bool:
	for requests: StructureRequests in peers:
		var map := requests.map
		var mine := map.structure_placement_at(sites[0])
		var mill := map.structure_placement_at(sites[1])
		if mine.is_empty() or mill.is_empty():
			return false
		var owner: int = mine["owner"]
		if (
			ProducerSlots.status(map, BuildCosts.MINE, owner) != Vector2i(1, 1)
			or ProducerSlots.status(map, BuildCosts.SAWMILL, owner) != Vector2i(1, 1)
		):
			return false
		var cart := map.get_node_or_null("MineCart_%d" % mine["id"]) as AnimatedSprite2D
		var saw := map.get_node_or_null("SawmillAnim_%d" % mill["id"]) as AnimatedSprite2D
		if (
			map.mine_production.elapsed(mine["id"]) != elapsed
			or map.sawmill_production.elapsed(mill["id"]) != elapsed
			or not map.mine_production.is_producing(mine["id"])
			or not map.sawmill_production.is_producing(mill["id"])
			or cart == null
			or not cart.is_visible_in_tree()
			or not cart.is_playing()
			or saw == null
			or not saw.is_visible_in_tree()
			or not saw.is_playing()
		):
			return false
	return true


func _chain_balances(peers: Array, owner_output: Vector2i) -> bool:
	for i in peers.size():
		var inventory: Inventory = peers[i].inventory
		var expected := owner_output if i == 1 else Vector2i.ZERO
		if (
			inventory.count_of(Inventory.WOOD) != expected.x
			or inventory.count_of(Inventory.STONE) != expected.y
		):
			return false
	return true
