extends "res://tests/helpers/test_helpers.gd"
## Host throw and blast geometry. Time cost: about 1.5 s.

const PLAYER := preload("res://Scripts/player/character_body_2d.tscn")
const MOB := preload("res://Mobs/mob.tscn")
const SOLDIER := preload("res://Mobs/soldier.tscn")
const WorldMap := preload("res://Scripts/world/TileMap.gd")


func _test_bomb_shot() -> int:
	print("-- test_bomb_shot")
	var scene := mount_main_scene()
	var world := scene.get_node("World")
	world.get_node("TowerGuns").set_physics_process(false)
	var map := world.get_node("worldMap") as WorldMap
	map.set_process(false)
	var bombs := world.get_node("BombThrows") as BombThrows
	var landing_cell := Vector2i(15, 8)
	var landing := map.to_global(map.map_to_local(landing_cell))
	var origin := landing - Vector2(80, 0)
	var thrower := _spawn(PLAYER, world, origin - AttackAim.ORIGIN, "1")
	var target := _spawn(PLAYER, world, landing + Vector2(40, 0), "2")
	var outside := _spawn(MOB, world.get_node("Mobs"), landing + Vector2(0, -25)) as Mob
	var inside := _spawn(MOB, world.get_node("Mobs"), landing + Vector2(0, -24)) as Mob
	var enemy := _spawn(SOLDIER, world.get_node("Soldiers"), landing + Vector2(-16, 0)) as Soldier
	var ally := _spawn(SOLDIER, world.get_node("Soldiers"), landing) as Soldier
	outside.hp = 5
	inside.hp = 5
	enemy.owner_peer = 2
	enemy.hp = 5
	ally.owner_peer = 1
	ally.hp = 5

	var flight_wall := Vector2i(12, 8)
	var blast_wall := Vector2i(15, 9)
	var second_wall := Vector2i(16, 9)
	var outside_wall := Vector2i(15, 10)
	var own_tower := Vector2i(13, 8)
	var enemy_castle := Vector2i(19, 8)
	map.replace_structures([["tower_wood", 1, own_tower], ["castle", 2, enemy_castle, 0, 2, true]])
	map.replace_wall_cells_from_host([flight_wall, blast_wall, second_wall, outside_wall])
	map.set_cell(1, flight_wall, TileCatalog.SOURCE_ID, TileCatalog.PALISADE_H)
	await physics_frame
	await physics_frame

	var fail := 0
	if (
		BombShot.contains(Vector2.ZERO, 40.0, Vector2(0.0, -40.0))
		or not BombShot.contains(Vector2.ZERO, 40.0, Vector2(40.0, 0.0))
		or not is_equal_approx(BombShot.travel_seconds(80.0), 0.25)
		or not is_equal_approx(BombShot.travel_seconds(160.0), 0.4)
		or not is_equal_approx(BombShot.travel_seconds(400.0), 0.65)
		or not is_equal_approx(BombShot.TIMING.blast_seconds, 0.28)
		or BombShot.arc_point(Vector2.ZERO, Vector2(160.0, 0.0), 0.5) != Vector2(80.0, -28.0)
	):
		printerr("FAIL bomb_shot: ellipse axes or default projectile timing")
		fail += 1

	map.archipelago_spacing = 10
	map.archipelago_world_extent = 14
	if (
		bombs.resolve(1, origin, Vector2(80, 0))
		or bombs.resolve(1, origin + Vector2(32, 0), Vector2.LEFT)
		or bombs.resolve(1, origin, Vector2(INF, 0))
	):
		printerr("FAIL bomb_shot: accepted an invalid landing, origin, or reach")
		fail += 1
	map.archipelago_world_extent = 32
	target.health.set_health_now(0)
	if bombs.resolve(2, target.global_position, Vector2.LEFT):
		printerr("FAIL bomb_shot: a dead player was allowed to throw")
		fail += 1
	target.health.set_health_now(6)

	var launched := Time.get_ticks_msec()
	if not bombs.resolve(1, origin, Vector2(80, 0)) or bombs.resolve(1, origin, Vector2(80, 0)):
		printerr("FAIL bomb_shot: valid throw or cooldown rejected incorrectly")
		fail += 1
	# The thrower steps into the landing area during flight.
	thrower.position = landing
	if not await wait_until(func() -> bool: return bombs.has_phase(BombThrows.Phase.FUSE), 1500):
		printerr("FAIL bomb_shot: pot did not land")
		fail += 1
	elif target.health.health != 6 or enemy.hp != 5 or map.wall_hp(blast_wall) != 14:
		printerr("FAIL bomb_shot: applied damage before the fuse elapsed")
		fail += 1
	if not await wait_until(func() -> bool: return target.health.health == 4, 2000):
		printerr("FAIL bomb_shot: player beyond the flight wall took no damage")
		fail += 1
	elif Time.get_ticks_msec() - launched < 1250:
		printerr("FAIL bomb_shot: damage landed before flight and the full fuse")
		fail += 1
	var health := [thrower.health.health, outside.hp, inside.hp, enemy.hp, ally.hp]
	if health != [6, 5, 3, 3, 5]:
		printerr(
			"FAIL bomb_shot: health of thrower, outside/inside mob, enemy/ally soldier: ", health
		)
		fail += 1
	if (
		map.wall_hp(flight_wall) != 14
		or map.wall_hp(blast_wall) != 10
		or map.wall_hp(second_wall) != 10
		or map.wall_hp(outside_wall) != 14
	):
		printerr("FAIL bomb_shot: expected 4 damage per wall inside the ellipse")
		fail += 1
	var ally_tower := map.structure_placement_at(own_tower)
	var castle := map.structure_placement_at(enemy_castle)
	if ally_tower.is_empty() or ally_tower.get("hp", 40) != 40 or castle.get("hp") != 58:
		printerr("FAIL bomb_shot: expected one blast hit on the castle and a full friendly tower")
		fail += 1
	thrower.position = origin - AttackAim.ORIGIN
	if (
		not await wait_until(bombs.is_ready.bind(1), 3000)
		or not bombs.resolve(1, origin, Vector2(80, 0))
		or not await wait_until(func() -> bool: return map.wall_hp(blast_wall) == 6, 2000)
		or map.wall_hp(second_wall) != 6
	):
		printerr("FAIL bomb_shot: two starter bombs must leave both early walls standing")
		fail += 1

	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_bomb_shot")
	return fail


func _test_bomber_under_tower_fire() -> int:
	print("-- test_bomber_under_tower_fire")
	var scene := mount_main_scene()
	var world := scene.get_node("World")
	var map := world.get_node("worldMap") as WorldMap
	map.set_process(false)
	var buildings := world.get_node("BuildingHealth") as BuildingHealth
	var bombs := world.get_node("BombThrows") as BombThrows
	var anchor := Vector2i(16, 8)
	var flag := anchor + Vector2i.UP
	# An exposed lane with the near edge of the tower on the edge of the blast.
	for x in range(flag.x - 10, flag.x + 2):
		var cell := Vector2i(x, flag.y)
		map.claim_ground(cell, TileCatalog.GRASS_A)
		map.erase_cell(1, cell)
	map.replace_structures([[DefenseStats.WOOD, 2, anchor]])
	var tower := map.to_global(map.map_to_local(flag))
	var id := buildings.placement_at(tower)
	var origin := tower - Vector2(144, 0)
	var bomber := _spawn(PLAYER, world, origin - AttackAim.ORIGIN, "1")
	await physics_frame
	var health := bomber.get_node("Health") as PlayerHealth
	var ok := buildings.hp(id) == 40
	for remaining in [38, 36, 34]:
		if (
			not ok
			or not await wait_until(bombs.is_ready.bind(1), 3000)
			or not bombs.resolve(1, origin, Vector2(240, 0))
			or not await wait_until(func() -> bool: return buildings.hp(id) == remaining, 2500)
			or not await wait_until(func() -> bool: return health.health < 6, 1000)
		):
			ok = false
			break
	if ok:
		print("PASS test_bomber_under_tower_fire")
	else:
		printerr(
			(
				"FAIL bomber_under_tower_fire: tower HP %d, bomber HP %d"
				% [buildings.hp(id), health.health]
			)
		)
	scene.queue_free()
	await process_frame
	return 0 if ok else 1


func _test_bomb_trees() -> int:
	print("-- test_bomb_trees")
	var scene := mount_main_scene()
	var world := scene.get_node("World")
	var map := world.get_node("worldMap") as WorldMap
	map.set_process(false)
	var params := _inland_params(11)
	params.starter_grove = [17, 8, 15, 10]
	map.apply_map_params(params)
	var center := Vector2i(15, 8)
	var inside := center + Vector2i(2, 0)
	var outside := center + Vector2i(0, 2)
	var target := map.to_global(map.map_to_local(center))
	map.generate_chunk(map.to_local(target))
	var origin := target - Vector2(80, 0)
	_spawn(PLAYER, world, origin - AttackAim.ORIGIN, "1")
	var bombs := world.get_node("BombThrows") as BombThrows
	var inventory := scene.get_node("Inventory") as Inventory
	var wood := inventory.count_of(Inventory.WOOD)
	var ok := map.has_tree(inside) and map.has_tree(outside)
	ok = bombs.resolve(1, origin, Vector2(80, 0)) and ok
	ok = (
		await wait_until(func() -> bool: return bombs.has_phase(BombThrows.Phase.BLAST), 3000)
		and ok
	)
	ok = map.predict_cell(inside)[1] == map.NO_PLANT and not map.has_tree(inside) and ok
	ok = map.has_tree(outside) and inventory.count_of(Inventory.WOOD) == wood and ok
	var saved := WorldSave.new(params)
	saved.object_changes = map.object_changes()
	var result := MapSave.save_world(saved, "bomb_trees")
	var loaded: WorldSave = MapSave.load_world(result.get("path", "")).get("world")
	if loaded == null:
		ok = false
	else:
		map.apply_map_params(loaded.params)
		map.restore_object_changes(loaded.object_changes)
		map.generate_chunk(map.to_local(target))
		ok = map.predict_cell(inside)[1] == map.NO_PLANT and not map.has_tree(inside) and ok
		ok = map.has_tree(outside) and ok
	scene.queue_free()
	await process_frame
	if ok:
		print("PASS test_bomb_trees")
	else:
		printerr(
			"FAIL bomb_trees: expected clearing inside the ellipse, zero wood and a saved clearing"
		)
	return 0 if ok else 1


func _spawn(resource: PackedScene, parent: Node, point: Vector2, name := "") -> Node2D:
	var actor := resource.instantiate() as Node2D
	if not name.is_empty():
		actor.name = name
	parent.add_child(actor)
	actor.global_position = point
	actor.set_physics_process(false)
	return actor


func _test_bomb_auto_target() -> int:
	print("-- test_bomb_auto_target")
	var scene := mount_main_scene()
	var world := scene.get_node("World")
	var bombs := world.get_node("BombThrows") as BombThrows
	var origin := Vector2(200, 200)
	var thrower := _spawn(PLAYER, world, origin - AttackAim.ORIGIN, "1")
	var player := _spawn(PLAYER, world, origin + Vector2(40, 0), "2")
	var mobs := world.get_node("Mobs")
	var mob := _spawn(MOB, mobs, origin + Vector2(0, 50)) as Mob
	var soldiers := world.get_node("Soldiers")
	var ally := _spawn(SOLDIER, soldiers, origin + Vector2(5, 0)) as Soldier
	var enemy := _spawn(SOLDIER, soldiers, origin + Vector2(-30, 0)) as Soldier
	ally.owner_peer = 1
	enemy.owner_peer = 2
	var fail := 0
	if bombs.auto_reach(thrower, origin, Vector2.UP) != Vector2(-30, 0):
		printerr("FAIL bomb_auto_target: nearest enemy soldier was not picked")
		fail += 1
	enemy.global_position = origin + Vector2(-89, 0)
	if bombs.auto_reach(thrower, origin, Vector2.UP) != Vector2(40, 0):
		printerr("FAIL bomb_auto_target: nearest enemy player was not picked")
		fail += 1
	player.health.set_health_now(0)
	if bombs.auto_reach(thrower, origin, Vector2.UP) != Vector2(0, 50):
		printerr("FAIL bomb_auto_target: nearest living mob was not picked")
		fail += 1
	mob.global_position = origin + Vector2(0, 89)
	if not bombs.auto_reach(thrower, origin, Vector2.UP).is_equal_approx(Vector2(0, -52.8)):
		printerr("FAIL bomb_auto_target: empty range did not fall back to 52.8 px along facing")
		fail += 1
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_bomb_auto_target")
	return fail


func _test_bomb_cooldown() -> int:
	print("-- test_bomb_cooldown")
	var scene := mount_main_scene()
	var world := scene.get_node("World")
	world.get_node("TowerGuns").set_physics_process(false)
	var map := world.get_node("worldMap") as WorldMap
	map.set_process(false)
	var bombs := world.get_node("BombThrows") as BombThrows
	var origin := Vector2(200, 200)
	var actor := _spawn(PLAYER, world, origin - AttackAim.ORIGIN, "1")
	var hp := actor.get_node("Health") as PlayerHealth
	var fail := 0
	if hp.bombs != 3:
		printerr("FAIL bomb_cooldown: expected 3 starting bombs")
		fail += 1
	var previous: float = Tuning.value(&"bomb.cooldown_seconds")
	Tuning.set_value(&"bomb.cooldown_seconds", 0.4)
	if not bombs.is_ready(1) or not bombs.resolve(1, origin, Vector2(40, 0)):
		printerr("FAIL bomb_cooldown: first throw rejected")
		fail += 1
	if bombs.is_ready(1) or bombs.resolve(1, origin, Vector2(40, 0)):
		printerr("FAIL bomb_cooldown: second throw during cooldown was accepted")
		fail += 1
	await create_timer(0.15).timeout
	if bombs.is_ready(1) or bombs.resolve(1, origin, Vector2(40, 0)):
		printerr("FAIL bomb_cooldown: throw accepted before the 0.4 s wait")
		fail += 1
	if not await wait_until(func() -> bool: return bombs.is_ready(1), 1000):
		printerr("FAIL bomb_cooldown: did not become ready after 0.4 s")
		fail += 1
	if not bombs.resolve(1, origin, Vector2(40, 0)):
		printerr("FAIL bomb_cooldown: throw after the 0.4 s wait rejected")
		fail += 1
	if not await wait_until(func() -> bool: return bombs.is_ready(1), 1000):
		printerr("FAIL bomb_cooldown: did not become ready before the longer wait")
		fail += 1
	Tuning.set_value(&"bomb.cooldown_seconds", 0.8)
	if not bombs.resolve(1, origin, Vector2(40, 0)):
		printerr("FAIL bomb_cooldown: throw with a 0.8 s wait rejected")
		fail += 1
	await create_timer(0.45).timeout
	if bombs.is_ready(1) or bombs.resolve(1, origin, Vector2(40, 0)):
		printerr("FAIL bomb_cooldown: 0.8 s wait was not honoured")
		fail += 1
	if not await wait_until(func() -> bool: return bombs.is_ready(1), 1000):
		printerr("FAIL bomb_cooldown: 0.8 s cooldown did not elapse")
		fail += 1
	if hp.bombs != 0 or bombs.resolve(1, origin, Vector2(40, 0)):
		printerr("FAIL bomb_cooldown: three accepted throws must exhaust the starting ammo")
		fail += 1
	Tuning.set_value(&"bomb.cooldown_seconds", previous)
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_bomb_cooldown")
	return fail
