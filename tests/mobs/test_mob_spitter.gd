extends "res://tests/helpers/test_helpers.gd"


func _test_mob_spitter_shots() -> int:
	print("-- test_mob_spitter_shots")
	var scene := mount_main_scene()
	var world := scene.get_node("World/worldMap") as TileMap
	var spawner := scene.get_node("World/Mobs") as MobSpawner
	var shots := spawner.get_node("Projectiles")
	var wall := Vector2i(9, 8)
	world.set_process(false)
	for x in range(4, 17):
		for y in range(5, 12):
			world.set_cell(0, Vector2i(x, y), TileCatalog.SOURCE_ID, TileCatalog.GRASS_A)
	var centre := world.to_global(world.map_to_local(wall))
	var player := add_combat_actor(scene, centre + Vector2(-100, 3))
	player.set_physics_process(false)
	var health := player.get_node("Health") as PlayerHealth
	var mob: Spitter = load("res://Mobs/spitter.tscn").instantiate()
	mob.name = "test_spitter"
	mob.setup(MobCatalog.SPITTER, centre + Vector2(24, 6), 7)
	spawner.add_child(mob)
	mob.set_physics_process(false)
	var fail := 0
	var timing := MobSpitProjectile.TIMING
	if (
		not is_equal_approx(timing.step_distance(0.25, 88.0), 14.0)
		or not is_equal_approx(timing.step_distance(0.25, 7.0), 7.0)
		or not is_equal_approx(timing.flight_range, 88.0)
		or not is_equal_approx(timing.impact_seconds, 0.2)
	):
		printerr("FAIL mob_spitter_shots default projectile timing")
		fail += 1
	mob.think(0.1)
	if mob.spit_winding:
		printerr("FAIL mob_spitter_shots wound up outside attack range")
		fail += 1
	player.global_position = centre + Vector2(-24, 3)
	mob.think(0.1)
	mob.think(0.699)
	if not mob.spit_winding or shots.get_child_count() != 1:
		printerr("FAIL mob_spitter_shots fired before its wind-up")
		fail += 1
	mob.think(0.002)
	if mob.spit_winding or shots.get_child_count() != 2:
		printerr("FAIL mob_spitter_shots wind-up did not produce one projectile")
		fail += 1
	for frame in 65:
		await physics_frame
	if health.health != 5:
		printerr(
			"FAIL mob_spitter_shots expected one half-heart of damage, got health ", health.health
		)
		fail += 1
	health.set_health_now(6)
	var cover: Array[Vector2i] = [wall]
	world.place_wall_cells(cover, 1)
	await physics_frame
	await physics_frame
	mob.think(1.099)
	if mob.spit_winding:
		printerr("FAIL mob_spitter_shots began winding up before cooldown expired")
		fail += 1
	mob.think(0.002)
	if not mob.spit_winding:
		printerr("FAIL mob_spitter_shots did not wind up after cooldown expired")
		fail += 1
	mob.think(0.8)
	for frame in 40:
		await physics_frame
	if not world.has_wall(wall) or health.health != 6 or shots.get_child_count() != 1:
		printerr("FAIL mob_spitter_shots projectile did not stop at the wall")
		fail += 1
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_mob_spitter_shots")
	return fail


func _test_mob_spitter_late_join() -> int:
	print("-- test_mob_spitter_late_join")
	var fail := 0
	for transport in ["udp", "websocket"]:
		var details := await _run_spit_interest(transport)
		if not details.is_empty():
			printerr("FAIL mob_spitter_late_join %s: %s" % [transport, details])
			fail += 1
	if fail == 0:
		print("PASS test_mob_spitter_late_join")
	return fail


func _run_spit_interest(transport: String) -> String:
	var websocket := transport == "websocket"
	var port := _free_udp_port()
	if websocket:
		var probe := TCPServer.new()
		if probe.listen(0, "127.0.0.1") != OK:
			return "could not reserve a TCP port"
		port = probe.get_local_port()
		probe.stop()
	var host = WebSocketMultiplayerPeer.new() if websocket else ENetMultiplayerPeer.new()
	if port == 0 or host.create_server(port) != OK:
		return "could not listen"
	var host_root := Node2D.new()
	host_root.name = "SpitHost"
	root.add_child(host_root)
	var host_mobs := _wire_spawner(host_root, host)
	var first := _start_spit_peer(websocket, port)
	var late: MobSpawner
	var details := "first peer did not connect"
	if await _wait_spit_peer(host_root.multiplayer, first):
		var first_hero := _add_spit_hero(host_root, first, Vector2.ZERO)
		var far := Vector2(4096, 0)
		# Spawn the distant pair first so receiving the nearer pair also
		# proves the earlier reliable spawn packets did not leak through.
		_spawn_spit_pair(host_mobs, "east", far, "Projectiles/spit_1")
		_spawn_spit_pair(host_mobs, "west", Vector2.ZERO, "Projectiles/spit_2")
		details = "first peer did not receive its nearby spitter and spit"
		if await wait_until(_sees_spit_pair.bind(first, "west", "Projectiles/spit_2"), 5000):
			if first.has_node("east") or first.has_node("Projectiles/spit_1"):
				details = "first peer received distant actors"
			else:
				late = _start_spit_peer(websocket, port)
				details = "late peer did not connect"
				if await _wait_spit_peer(host_root.multiplayer, late):
					_add_spit_hero(host_root, late, far)
					details = await _check_spit_interest(first, late, first_hero, far)
	var mounts: Array[Node] = [host_root, first.get_parent()]
	if late != null:
		mounts.append(late.get_parent())
	for mount in mounts:
		var path := mount.get_path()
		var peer := mount.multiplayer.multiplayer_peer
		mount.free()
		peer.close()
		tree.set_multiplayer(null, path)
	return details


func _start_spit_peer(websocket: bool, port: int) -> MobSpawner:
	var at := Node2D.new()
	root.add_child(at)
	var peer: MultiplayerPeer
	if websocket:
		var socket := WebSocketMultiplayerPeer.new()
		socket.create_client("ws://127.0.0.1:%d" % port)
		peer = socket
	else:
		var enet := ENetMultiplayerPeer.new()
		enet.create_client("127.0.0.1", port)
		peer = enet
	return _wire_spawner(at, peer)


func _wait_spit_peer(host: MultiplayerAPI, mobs: MobSpawner) -> bool:
	return await wait_until(
		func() -> bool:
			return (
				(
					mobs.multiplayer.multiplayer_peer.get_connection_status()
					== MultiplayerPeer.CONNECTION_CONNECTED
				)
				and mobs.multiplayer.get_unique_id() in host.get_peers()
			),
		5000
	)


func _add_spit_hero(host: Node2D, client: MobSpawner, at: Vector2) -> CharacterBody2D:
	var hero := CharacterBody2D.new()
	hero.name = str(client.multiplayer.get_unique_id())
	hero.position = at
	host.add_child(hero)
	return hero


func _spawn_spit_pair(mobs: MobSpawner, label: String, at: Vector2, path: String) -> void:
	var factory := mobs.get_node("MultiplayerSpawner") as MultiplayerSpawner
	var data := {"name": label, "type": MobCatalog.SPITTER, "pos": at, "seed": 7}
	var mob := factory.spawn(data) as Spitter
	mob.set_physics_process(false)
	mob.spit_winding = true
	(mobs.get_node("Projectiles") as MobProjectiles).fire(at + Vector2(4, -6), at + Vector2(64, -6))
	mobs.get_node(path).set_physics_process(false)


func _sees_spit_pair(mobs: MobSpawner, label: String, path: String) -> bool:
	var mob := mobs.get_node_or_null(label) as Spitter
	return mob != null and mob.spit_winding and mobs.has_node(path)


func _spit_pair_gone(mobs: MobSpawner, label: String, path: String) -> bool:
	return not mobs.has_node(label) and not mobs.has_node(path)


func _check_spit_interest(
	first: MobSpawner, late: MobSpawner, hero: CharacterBody2D, far: Vector2
) -> String:
	var east_shot := "Projectiles/spit_1"
	var west_shot := "Projectiles/spit_2"
	if not await wait_until(_sees_spit_pair.bind(late, "east", east_shot), 5000):
		return "late peer did not receive its nearby spitter and in-flight spit"
	hero.position = far
	if not await wait_until(_sees_spit_pair.bind(first, "east", east_shot), 5000):
		return "approaching hero did not receive the spitter and spit"
	if not await wait_until(_spit_pair_gone.bind(first, "west", west_shot), 5000):
		return "moving away did not remove the first pair"
	hero.position = Vector2.ZERO
	if not await wait_until(_sees_spit_pair.bind(first, "west", west_shot), 5000):
		return "returning hero did not receive the first pair again"
	if not await wait_until(_spit_pair_gone.bind(first, "east", east_shot), 5000):
		return "returning hero kept distant actors"
	return await _check_late_spit_flight(late, hero.get_parent(), far)


func _check_late_spit_flight(late: MobSpawner, host: Node, far: Vector2) -> String:
	var east_shot := "Projectiles/spit_1"
	if not _sees_spit_pair(late, "east", east_shot):
		return "late peer lost nearby actors when the first hero left"
	if late.has_node("west") or late.has_node("Projectiles/spit_2"):
		return "late peer received distant actors after the first hero moved"
	var shot := late.get_node(east_shot) as MobSpitProjectile
	if not shot.position.is_equal_approx(far + Vector2(4, -6)):
		return "late peer received an incorrect projectile position"
	var host_shot := host.get_node("Mobs/" + east_shot) as MobSpitProjectile
	host_shot.set_physics_process(true)
	var moved := func() -> bool:
		var current := late.get_node_or_null(east_shot) as MobSpitProjectile
		return current != null and current.position.x > far.x + 12.0
	if not await wait_until(moved, 5000):
		return "late peer did not see spit move"
	if not await wait_until(func() -> bool: return not late.has_node(east_shot), 5000):
		return "late peer did not see spit expire"
	return ""


func _wire_spawner(at: Node2D, peer: MultiplayerPeer) -> MobSpawner:
	var api := SceneMultiplayer.new()
	tree.set_multiplayer(api, at.get_path())
	api.multiplayer_peer = peer
	var mobs := MobSpawner.new()
	mobs.name = "Mobs"
	var factory := MultiplayerSpawner.new()
	factory.name = "MultiplayerSpawner"
	factory.spawn_path = NodePath("..")
	mobs.add_child(factory)
	at.add_child(mobs)
	return mobs
