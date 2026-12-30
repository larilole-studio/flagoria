extends "res://tests/helpers/test_helpers.gd"


func _test_castle_travel_two_players() -> int:
	var host := mount_main_scene()
	host.name = "Flagoria"
	var client := mount_main_scene()
	var late := mount_main_scene()
	for scene in [host, client, late]:
		set_multiplayer(SceneMultiplayer.new(), scene.get_path())
	var port := _free_udp_port()
	var ok: bool = (
		port != 0
		and host.setup_server(_spawn_params(11, 0.003), port, false) == OK
		and await _join_travel_world(host, client, port)
		and await _exercise_travel(host, client, late, port)
	)
	for scene in [late, client, host]:
		var path: NodePath = scene.get_path()
		scene.process_mode = Node.PROCESS_MODE_DISABLED
		var peer: MultiplayerPeer = scene.multiplayer.multiplayer_peer
		if peer != null:
			peer.close()
		scene.queue_free()
		await process_frame
		set_multiplayer(null, path)
	if not ok:
		printerr("FAIL castle travel: validation, hero-only arrival, late join or saved cooldown")
	return 0 if ok else 1


func _join_travel_world(host: Node, client: Node, port: int) -> bool:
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
				and client.has_node("World/1")
			),
		7000
	)


func _exercise_travel(host: Node, client: Node, late: Node, port: int) -> bool:
	var map: TileMap = host.get_node("World/worldMap")
	var hero: CharacterBody2D = host.get_node_or_null("World/1")
	if hero == null:
		return false
	var mobs: MobSpawner = host.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	var setup := _travel_castles(map)
	if setup.is_empty():
		return false
	var source: Vector2i = setup["source"]
	var destination: Vector2i = setup["destination"]
	var source_id: int = map.structure_placement_at(source)["id"]
	var destination_id: int = map.structure_placement_at(destination)["id"]
	var stand := map.to_global(map.map_to_local(source + Vector2i.DOWN))
	var land := map.to_global(map.map_to_local(destination + Vector2i.DOWN))
	hero.global_position = stand
	var soldiers: SoldierRequests = host.get_node("World/Soldiers")
	var recruit := soldiers.spawn_saved({"owner": 1, "pos": stand, "order": "hold"})
	if recruit == null:
		return false
	var soldier_position := recruit.global_position
	var clock: Node = root.get_node("DayNight")
	clock.match_seconds = 700.0
	var travel: CastleTravel = host.get_node("World/CastleTravel")
	var both := [WorldSave.cell_key(source), WorldSave.cell_key(destination)]
	travel.restore_state({"gates": {both[0]: [1, 0.0], both[1]: [1, 0.0]}, "visits": {"1": both}})
	if travel.host_begin(client.multiplayer.get_unique_id(), source_id, destination_id):
		return false
	if not _walk_interrupts(travel, hero, source_id, destination_id, stand):
		return false
	clock.match_seconds = 711.0
	travel.advance_channels()
	return (
		hero.global_position == land
		and recruit.global_position == soldier_position
		and await wait_until(_hero_at.bind(client, land), 5000)
		and await _join_travel_world(host, late, port)
		and await wait_until(_hero_at.bind(late, land), 5000)
		and _restore_warp_cooldown(travel, source_id, destination_id)
	)


func _walk_interrupts(
	travel: CastleTravel, hero: Node2D, source: int, destination: int, stand: Vector2
) -> bool:
	if not travel.host_begin(1, source, destination):
		return false
	hero.global_position += Vector2(4, 0)
	travel.advance_channels()
	hero.global_position = stand
	return travel.host_begin(1, source, destination)


func _hero_at(scene: Node, land: Vector2) -> bool:
	var remote: Node2D = scene.get_node_or_null("World/1")
	return remote != null and remote.global_position.distance_to(land) < 1.0


func _restore_warp_cooldown(travel: CastleTravel, source: int, destination: int) -> bool:
	var saved := WorldSave.new()
	saved.castle_travel = travel.save_state()
	var restored := WorldSave.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(saved.world_to_dict()))
	if not restored.world_from_dict(data).is_empty():
		return false
	travel.restore_state(restored.castle_travel)
	return not travel.host_begin(1, destination, source)


func _travel_castles(map: TileMap) -> Dictionary:
	var source := StartCastle.home_anchor(map, 1)
	var castle := StructurePlacer.load_named("castle")
	var destination := Vector2i.MAX
	for cell: Vector2i in map.get_used_cells(0):
		if cell.distance_to(source) < 10.0 or not map.predicted_clear(cell + Vector2i.DOWN):
			continue
		if (
			WorldCellQueries.on_land(map, cell + Vector2i.DOWN)
			and map.can_place_structure(castle, cell).is_empty()
		):
			destination = cell
			break
	if destination == Vector2i.MAX:
		return {}
	var fixtures := [
		["castle", 1, source, 0, 1, true, 85, 5, 1], ["castle", 1, destination, 0, 2, false, 85, 5]
	]
	if map.replace_structures(fixtures) != 2:
		return {}
	return {"source": source, "destination": destination}
