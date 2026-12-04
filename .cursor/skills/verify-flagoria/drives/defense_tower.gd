## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11
## The host's castle is a player-owned flag tower. A body named "2" stands in
## range, then out of range. Snapshots: tower-in-range, tower-impact, tower-out-of-range.


func run() -> void:
	step("start")
	if not await start_game():
		return
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.set_physics_process(false)
	mobs.clear_mobs()
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var flag := _castle_flag(map)
	var centre: Vector2 = map.to_global(map.map_to_local(flag))
	# The gate is south of the flag. 50 px is the clear gate-front cell, inside
	# the 80 px range. The host starts on that same cell and would block the
	# ray, so step them east of the shot. 140 px is outside the range.
	var host := hero()
	var host_spot := _land_spot(map, centre + Vector2(36, 70))
	var in_range := _land_spot(map, centre + Vector2(0, 50))
	var out_of_range := _outside_range(map, centre)
	if (
		flag == Vector2i.ZERO
		or not host_spot.is_finite()
		or not in_range.is_finite()
		or not out_of_range.is_finite()
		or in_range.distance_to(centre) >= 80.0
		or out_of_range.distance_to(centre) <= 80.0
	):
		printerr(
			"defense tower: no land at the required ranges: ",
			centre,
			host_spot,
			in_range,
			out_of_range
		)
		done(false)
		return
	host.global_position = host_spot
	var foe := _foe(in_range)
	var health: PlayerHealth = foe.get_node("Health")
	var before := health.health
	var guns: TowerGuns = current_scene.get_node("World/TowerGuns")
	step("in-range")
	if (
		not await wait_until(
			func() -> bool:
				return guns.arrows.any(
					func(arrow): return arrow.in_flight() and arrow.elapsed >= 0.1
				),
			4.0
		)
		or health.health != before
	):
		printerr("defense tower: missing flight or early damage")
		done(false)
		return
	await snapshot("tower-in-range")
	step("impact")
	if (
		not await wait_until(
			func() -> bool: return guns.arrows.any(func(arrow): return not arrow.in_flight()), 1.0
		)
		or health.health != before - 1
	):
		printerr("defense tower: missing impact or damage at arrival")
		done(false)
		return
	await snapshot("tower-impact")
	step("out-of-range")
	var seen := health.health
	foe.global_position = out_of_range
	var started := Time.get_ticks_msec()
	var dropped := false
	if not await wait_until(
		func() -> bool:
			if health.health < seen:
				dropped = true
				return true
			return Time.get_ticks_msec() - started >= 2000,
		5.0
	):
		printerr("defense tower: the out-of-range wait did not finish")
		done(false)
		return
	if dropped:
		printerr("defense tower: health fell outside range to %s" % health.health)
		done(false)
		return
	await snapshot("tower-out-of-range")
	done(true)


func _land_spot(map: TileMap, at: Vector2) -> Vector2:
	if WorldCellQueries.valid_position(map, map.to_local(at)):
		return at
	var cell: Variant = WorldCellQueries.nearest_land(map, map.local_to_map(map.to_local(at)))
	return map.to_global(map.map_to_local(cell)) if cell != null else Vector2.INF


func _outside_range(map: TileMap, centre: Vector2) -> Vector2:
	var preferred := centre + Vector2(0, 140)
	var cell := map.local_to_map(map.to_local(preferred))
	var best := Vector2.INF
	var distance := INF
	for y in range(-12, 13):
		for x in range(-12, 13):
			var candidate := cell + Vector2i(x, y)
			var at := map.to_global(map.map_to_local(candidate))
			var score := at.distance_squared_to(preferred)
			if score >= distance or at.distance_to(centre) <= 88.0:
				continue
			if WorldCellQueries.is_buildable(map, candidate) and map.predicted_clear(candidate):
				distance = score
				best = at
	return best


func _castle_flag(map: TileMap) -> Vector2i:
	var placed: Dictionary = map.placed_structures()
	var towers: Dictionary = map._structures.towers()
	for id in placed:
		if str(placed[id]["name"]) == "castle" and int(placed[id]["owner"]) == 1 and towers.has(id):
			return towers[id][0]
	return Vector2i.ZERO


func _foe(at: Vector2) -> CharacterBody2D:
	## Offline the host is body "1". This body is the other player the tower shoots.
	var body: CharacterBody2D = load("res://Scripts/player/character_body_2d.tscn").instantiate()
	body.name = "2"
	body.set_multiplayer_authority(2)
	var cam := body.get_node_or_null("Camera2D") as Camera2D
	if cam:
		cam.enabled = false
	var world: Node2D = current_scene.get_node("World")
	body.position = world.to_local(at)
	world.add_child(body)
	body.set_physics_process(false)
	return body
