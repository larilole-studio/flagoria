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
	var port := _free_udp_port()
	var host := ENetMultiplayerPeer.new()
	var peer := ENetMultiplayerPeer.new()
	if port == 0 or host.create_server(port) != OK:
		printerr("FAIL mob_spitter_late_join could not listen")
		return 1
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
	(host_mobs.get_node("Projectiles") as MobProjectiles).fire(Vector2(4, -6), Vector2(64, -6))
	var shot_path := "Projectiles/spit_1"
	var host_shot := host_mobs.get_node_or_null(shot_path) as MobSpitProjectile
	var fail := 0
	if host_shot == null:
		printerr("FAIL mob_spitter_late_join host has no projectile")
		fail += 1
	else:
		host_shot.set_physics_process(false)
	var peer_root := Node2D.new()
	peer_root.name = "SpitPeer"
	root.add_child(peer_root)
	if peer.create_client("127.0.0.1", port) != OK:
		printerr("FAIL mob_spitter_late_join could not connect")
		fail += 1
	var peer_mobs := _wire_spawner(peer_root, peer)
	var budget := WaitBudget.new(5000)
	var replica: MobSpitProjectile
	var peer_mob: Spitter
	while budget.has_time():
		replica = peer_mobs.get_node_or_null(shot_path) as MobSpitProjectile
		peer_mob = peer_mobs.get_node_or_null("spitter") as Spitter
		if replica != null and peer_mob != null and peer_mob.spit_winding:
			break
		await process_frame
	if peer_mob == null or peer_mob.mob_type != MobCatalog.SPITTER or not peer_mob.spit_winding:
		printerr("FAIL mob_spitter_late_join missing spitter or wind-up on joining peer")
		fail += 1
	if replica == null or replica.position.distance_to(Vector2(4, -6)) > 0.01:
		printerr("FAIL mob_spitter_late_join joining peer did not see in-flight shot")
		fail += 1
	elif host_shot != null:
		host_shot.set_physics_process(true)
		budget = WaitBudget.new(5000)
		var moved := false
		while budget.has_time() and is_instance_valid(replica):
			await process_frame
			if is_instance_valid(replica) and replica.position.x > 12.0:
				moved = true
		if not moved or is_instance_valid(replica):
			printerr("FAIL mob_spitter_late_join projectile did not move and expire on peer")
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
	if fail == 0:
		print("PASS test_mob_spitter_late_join")
	return fail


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
