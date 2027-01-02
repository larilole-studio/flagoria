extends "res://tests/helpers/test_helpers.gd"

const DedicatedWorld := preload("res://Scripts/net/dedicated_server.gd")


func _test_castle_travel_two_players() -> int:
	var clock: Node = root.get_node("DayNight")
	var match_seconds: float = clock.match_seconds
	var host := mount_main_scene()
	host.name = "Flagoria"
	var client := mount_main_scene()
	var late := mount_main_scene()
	for scene in [host, client, late]:
		set_multiplayer(SceneMultiplayer.new(), scene.get_path())
	var port := _free_udp_port()
	var ok: bool = (
		port != 0
		and DedicatedWorld.open_world(host, _spawn_params(11, 0.003), port) == OK
		and await _join_travel_world(host, client, port, "Traveler")
		and await _exercise_travel(host, client, late, port)
	)
	for scene in [late, client, host]:
		var path: NodePath = scene.get_path()
		scene.process_mode = Node.PROCESS_MODE_DISABLED
		var peer: MultiplayerPeer = scene.multiplayer.multiplayer_peer
		scene.queue_free()
		await process_frame
		if peer != null:
			peer.close()
		set_multiplayer(null, path)
	MapGen.reset_to_defaults()
	clock.match_seconds = match_seconds
	if not ok:
		printerr("FAIL castle travel: validation, hero-only arrival, late join or saved cooldown")
	return 0 if ok else 1


func _join_travel_world(host: Node, client: Node, port: int, username: String) -> bool:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client("127.0.0.1", port) != OK:
		return false
	var sessions: Node = client.get_node("PlayerSessions")
	sessions.key_path_override = "user://castle-travel-%d-%s.key" % [port, username]
	sessions.configure_client("127.0.0.1", port, username)
	client.multiplayer.multiplayer_peer = peer
	var joined := await wait_until(
		func() -> bool:
			return (
				peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
				and peer.get_unique_id() in host.multiplayer.get_peers()
				and client.world_params != null
				and client.has_node("World/%d" % peer.get_unique_id())
			),
		10000
	)
	if not joined:
		printerr("Castle travel: join timed out for ", username)
	return joined


func _exercise_travel(host: Node, client: Node, late: Node, port: int) -> bool:
	var map: TileMap = host.get_node("World/worldMap")
	var owner := client.multiplayer.get_unique_id()
	var hero: CharacterBody2D = host.get_node_or_null("World/%d" % owner)
	if hero == null:
		printerr("Castle travel: the host has no copy of the traveler")
		return false
	var mobs: MobSpawner = host.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	var setup := _travel_castles(map, owner)
	if setup.is_empty():
		printerr("Castle travel: could not place the two castle fixtures")
		return false
	var source: Vector2i = setup["source"]
	var destination: Vector2i = setup["destination"]
	var source_id: int = map.structure_placement_at(source)["id"]
	var destination_id: int = map.structure_placement_at(destination)["id"]
	var stand := map.to_global(map.map_to_local(source + Vector2i.DOWN))
	var land := map.to_global(map.map_to_local(destination + Vector2i.DOWN))
	hero.global_position = stand
	var client_hero := client.get_node("World/%d" % owner) as CharacterBody2D
	client_hero.set_physics_process(false)
	client_hero.global_position = stand
	var soldiers: SoldierRequests = host.get_node("World/Soldiers")
	var recruit := soldiers.spawn_saved({"owner": owner, "pos": stand, "order": "hold"})
	if recruit == null:
		printerr("Castle travel: could not stage a soldier at the origin")
		return false
	var soldier_position := recruit.global_position
	var clock: Node = root.get_node("DayNight")
	clock.match_seconds = 700.0
	var travel: CastleTravel = host.get_node("World/CastleTravel")
	var both := [WorldSave.cell_key(source), WorldSave.cell_key(destination)]
	var kingdom: int = host.get_node("PlayerSessions").kingdom_owner.call(owner)
	travel.restore_state(
		{
			"gates": {both[0]: [kingdom, 0.0], both[1]: [kingdom, 0.0]},
			"visits": {str(kingdom): both}
		}
	)
	if travel.host_begin(1, source_id, destination_id):
		printerr("Castle travel: the host let a different kingdom start the warp")
		return false
	if not _walk_interrupts(travel, hero, owner, source_id, destination_id, stand):
		printerr("Castle travel: the host did not accept a new channel after movement")
		return false
	clock.match_seconds = 711.0
	travel.advance_channels()
	if hero.global_position != land:
		printerr("Castle travel: host hero stayed at ", hero.global_position, " instead of ", land)
	return (
		hero.global_position == land
		and recruit.global_position == soldier_position
		and await _await_hero_at(client, owner, land)
		and await _restore_warp_cooldown(
			travel, client.get_node("World/CastleTravel"), destination_id
		)
		and await _join_travel_world(host, late, port, "Late traveler")
		and await _await_hero_at(late, owner, land)
	)


func _walk_interrupts(
	travel: CastleTravel, hero: Node2D, owner: int, source: int, destination: int, stand: Vector2
) -> bool:
	if not travel.host_begin(owner, source, destination):
		return false
	hero.global_position += Vector2(4, 0)
	travel.advance_channels()
	hero.global_position = stand
	return travel.host_begin(owner, source, destination)


func _await_hero_at(scene: Node, owner: int, land: Vector2) -> bool:
	var arrived := await wait_until(
		func() -> bool:
			var remote: Node2D = scene.get_node_or_null("World/%d" % owner)
			return remote != null and remote.global_position.distance_to(land) < 1.0,
		5000
	)
	if not arrived:
		printerr("Castle travel: hero did not arrive on ", scene.name)
	return arrived


func _restore_warp_cooldown(
	travel: CastleTravel, client_travel: CastleTravel, destination: int
) -> bool:
	var saved := WorldSave.new()
	saved.castle_travel = travel.save_state()
	var restored := WorldSave.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(saved.world_to_dict()))
	if not restored.world_from_dict(data).is_empty():
		return false
	travel.restore_state(restored.castle_travel)
	client_travel.inspect(destination)
	var refused := await wait_until(
		func() -> bool:
			var options: Array = client_travel.offer().get("options", [])
			return options.size() == 1 and str(options[0][2]).begins_with("Warp cooldown"),
		5000
	)
	if not refused:
		printerr("Castle travel: restored cooldown offer was ", client_travel.offer())
	return refused


func _travel_castles(map: TileMap, owner: int) -> Dictionary:
	var source := StartCastle.home_anchor(map, owner)
	var destination: Variant = StartCastle.find_anchor(map, StartCastle.structure(), source, 8)
	if destination == null:
		return {}
	var fixtures := [
		["castle", owner, source, 0, 1, true, 85, 5, owner],
		["castle", owner, destination, 0, 2, false, 85, 5]
	]
	if map.replace_structures(fixtures) != 2:
		return {}
	return {"source": source, "destination": destination}
