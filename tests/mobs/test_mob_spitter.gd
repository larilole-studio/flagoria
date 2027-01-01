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


func _test_mob_spitter_reuses_volley() -> int:
	print("-- test_mob_spitter_reuses_volley")
	var shots := MobProjectiles.new()
	root.add_child(shots)
	var ids: Array[int] = []
	var fail := 0
	for wave in 3:
		var from := Vector2(4000, 4000 + wave * 40)
		var heading := Vector2.RIGHT if wave == 0 else Vector2.LEFT
		var wall_offset := heading * 28 if wave < 2 else -heading * 28
		var wall := _shot_wall(from + wall_offset + Vector2(0, 8), 22.0)
		shots.add_child(wall)
		await physics_frame
		var volley: Array[MobSpitProjectile] = []
		for lane in 3:
			var start := from + Vector2(0, lane * 8)
			shots.fire(start, start + heading * 100, wave + lane + 1)
			var shot := shots.get_node("spit_%d" % (wave * 3 + lane + 1)) as MobSpitProjectile
			volley.append(shot)
			if wave == 0:
				ids.append(shot.get_instance_id())
			if (
				shot.position != start
				or shot.heading != heading
				or shot.impacted
				or shot.damage != wave + lane + 1
				or shot.get_instance_id() not in ids
			):
				printerr("FAIL mob_spitter_reuses_volley stale launch state or new instance")
				fail += 1
		for frame in 34:
			await physics_frame
		if wave < 2:
			for shot in volley:
				if is_instance_valid(shot) and shot.is_inside_tree() and shot.impacted:
					continue
				printerr("FAIL mob_spitter_reuses_volley missing impact effect")
				fail += 1
		for frame in 21:
			await physics_frame
		if wave == 2:
			for frame in 29:
				await physics_frame
			if (
				not is_instance_valid(volley[1])
				or not volley[1].is_inside_tree()
				or volley[1].position.x >= from.x - 75
			):
				printerr("FAIL mob_spitter_reuses_volley reused shot did not regain flight range")
				fail += 1
			for frame in 21:
				await physics_frame
		if shots.get_child_count() != 2:
			printerr("FAIL mob_spitter_reuses_volley spent shot stayed in the tree")
			fail += 1
		wall.queue_free()
	shots.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_mob_spitter_reuses_volley")
	return fail


func _test_mob_spitter_late_join() -> int:
	print("-- test_mob_spitter_late_join")
	var host := ENetMultiplayerPeer.new()
	var peer := ENetMultiplayerPeer.new()
	var port := _free_udp_port()
	if port == 0 or host.create_server(port) != OK:
		printerr("FAIL mob_spitter_late_join could not start UDP peers")
		return 1
	var fail := await _check_spit_volley(host, peer, port)
	var listener := TCPServer.new()
	if listener.listen(0, "127.0.0.1") != OK:
		printerr("FAIL mob_spitter_late_join could not reserve WebSocket port")
		return fail + 1
	port = listener.get_local_port()
	listener.stop()
	var socket := WebSocketMultiplayerPeer.new()
	var remote := WebSocketMultiplayerPeer.new()
	if socket.create_server(port, "127.0.0.1") != OK:
		printerr("FAIL mob_spitter_late_join could not start WebSocket peers")
		return fail + 1
	fail += await _check_spit_volley(
		preload("res://Scripts/net/websocket_server_peer.gd").new(socket), remote, port
	)
	if fail == 0:
		print("PASS test_mob_spitter_late_join")
	return fail


func _check_spit_volley(host: MultiplayerPeer, peer: MultiplayerPeer, port: int) -> int:
	var host_root := Node2D.new()
	host_root.name = "SpitHost"
	root.add_child(host_root)
	var host_mobs := _wire_spawner(host_root, host)
	var factory := host_mobs.get_node("MultiplayerSpawner") as MultiplayerSpawner
	var mob := (
		factory.spawn(
			{"name": "spitter", "type": MobCatalog.SPITTER, "pos": Vector2.ZERO, "seed": 7}
		)
		as Spitter
	)
	mob.set_physics_process(false)
	mob.spit_winding = true
	var shots := host_mobs.get_node("Projectiles") as MobProjectiles
	host_root.add_child(_shot_wall(Vector2(60, -6)))
	await physics_frame
	shots.fire(Vector2(4, -6), Vector2(100, -6))
	shots.fire(Vector2(4, -24), Vector2(100, -24))
	var hit_shot := shots.get_node("spit_1") as MobSpitProjectile
	var miss_shot := shots.get_node("spit_2") as MobSpitProjectile
	var budget := WaitBudget.new(5000)
	while budget.has_time() and hit_shot.position.x < 14.0:
		await physics_frame
	hit_shot.set_physics_process(false)
	miss_shot.set_physics_process(false)
	var join_pos := hit_shot.position
	var connect_status := (
		(peer as ENetMultiplayerPeer).create_client("127.0.0.1", port)
		if peer is ENetMultiplayerPeer
		else (peer as WebSocketMultiplayerPeer).create_client("ws://127.0.0.1:%d" % port)
	)
	var peer_root := Node2D.new()
	peer_root.name = "SpitPeer"
	root.add_child(peer_root)
	var peer_mobs := _wire_spawner(peer_root, peer)
	budget = WaitBudget.new(5000)
	var replica: MobSpitProjectile
	var miss_replica: MobSpitProjectile
	var peer_mob: Spitter
	while connect_status == OK and budget.has_time():
		replica = peer_mobs.get_node_or_null("Projectiles/spit_1") as MobSpitProjectile
		miss_replica = peer_mobs.get_node_or_null("Projectiles/spit_2") as MobSpitProjectile
		peer_mob = peer_mobs.get_node_or_null("spitter") as Spitter
		if replica != null and miss_replica != null and peer_mob != null and peer_mob.spit_winding:
			break
		await process_frame
	var fail := 0
	if (
		peer_mob == null
		or peer_mob.mob_type != MobCatalog.SPITTER
		or not peer_mob.spit_winding
		or replica == null
		or miss_replica == null
		or not replica.position.is_equal_approx(join_pos)
		or join_pos.x < 14.0
		or replica.impacted
		or miss_replica.impacted
	):
		printerr(
			"FAIL mob_spitter_late_join missing wind-up or in-flight volley on ", peer.get_class()
		)
		fail += 1
	else:
		hit_shot.set_physics_process(true)
		miss_shot.set_physics_process(true)
		budget = WaitBudget.new(5000)
		var moved := false
		var impacted := false
		while budget.has_time() and (is_instance_valid(replica) or is_instance_valid(miss_replica)):
			await process_frame
			if is_instance_valid(replica):
				moved = moved or replica.position.x > join_pos.x + 8.0
				impacted = impacted or (replica.impacted and absf(replica.position.x - 58.0) < 1.0)
			if is_instance_valid(miss_replica) and miss_replica.impacted:
				printerr("FAIL mob_spitter_late_join missed shot showed an impact")
				fail += 1
				break
		if (
			not moved
			or not impacted
			or is_instance_valid(replica)
			or is_instance_valid(miss_replica)
		):
			printerr("FAIL mob_spitter_late_join incomplete volley on ", peer.get_class())
			fail += 1
		shots.fire(Vector2(4, -6), Vector2(100, -6))
		budget = WaitBudget.new(5000)
		while budget.has_time():
			replica = peer_mobs.get_node_or_null("Projectiles/spit_3") as MobSpitProjectile
			if replica != null and not replica.impacted and replica.position.x > 8.0:
				break
			await process_frame
		if replica == null or replica.impacted or replica.position.x <= 8.0:
			printerr(
				"FAIL mob_spitter_late_join reused shot did not replicate on ", peer.get_class()
			)
			fail += 1
	var peer_path := peer_root.get_path()
	var host_path := host_root.get_path()
	host_mobs.clear_mobs()
	budget = WaitBudget.new(5000)
	while budget.has_time() and is_instance_valid(peer_mob):
		await process_frame
	peer_root.queue_free()
	host_root.queue_free()
	await process_frame
	peer.close()
	host.close()
	tree.set_multiplayer(null, peer_path)
	tree.set_multiplayer(null, host_path)
	return fail


func _shot_wall(at: Vector2, height := 6.0) -> StaticBody2D:
	var wall := StaticBody2D.new()
	wall.position = at
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(4, height)
	shape.shape = rect
	wall.add_child(shape)
	return wall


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
