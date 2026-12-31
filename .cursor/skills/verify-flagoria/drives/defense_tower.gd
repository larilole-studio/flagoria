## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49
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
	var positions := _scene_positions(map)
	if positions.is_empty():
		done(false)
		return
	hero().global_position = positions.host
	var foe := _foe(positions.inside)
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
	foe.global_position = positions.outside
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


func _scene_positions(map: TileMap) -> Dictionary:
	var flag := _castle_flag(map)
	if flag == Vector2i.ZERO:
		printerr("defense tower: the host castle has no flag")
		return {}
	var centre: Vector2 = map.to_global(map.map_to_local(flag))
	var space := map.get_world_2d().direct_space_state
	var inside := _land_spot(
		map,
		centre + Vector2(0, 50),
		func(at: Vector2) -> bool:
			return (
				centre.distance_to(at) < 70.0
				and AttackAim.clear_shot(
					space, centre + centre.direction_to(at) * TowerGuns.LOS_LEAD, at
				)
			)
	)
	var guns: TowerGuns = current_scene.get_node("World/TowerGuns")
	var reach := guns.firing_range()
	var outside := _land_spot(
		map,
		centre + Vector2(0, reach + 48.0),
		func(at: Vector2) -> bool: return centre.distance_to(at) > reach
	)
	var host_spot := _land_spot(
		map,
		centre + Vector2(36, 70),
		func(at: Vector2) -> bool: return absf(at.x - inside.x) >= 24.0
	)
	if not (inside.is_finite() and outside.is_finite() and host_spot.is_finite()):
		printerr("defense tower: no clear land positions around the flag")
		return {}
	return {"host": host_spot, "inside": inside, "outside": outside}


func _castle_flag(map: TileMap) -> Vector2i:
	var placed: Dictionary = map.placed_structures()
	var towers: Dictionary = map._structures.towers()
	for id in placed:
		if str(placed[id]["name"]) == "castle" and int(placed[id]["owner"]) == 1 and towers.has(id):
			return towers[id][0]
	return Vector2i.ZERO


func _land_spot(map: TileMap, wanted: Vector2, matches: Callable) -> Vector2:
	var target := map.local_to_map(map.to_local(wanted))
	for radius in range(7):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := target + Vector2i(x, y)
				var at := map.to_global(map.map_to_local(cell))
				if (
					WorldCellQueries.on_land(map, cell)
					and map.predicted_clear(cell)
					and matches.call(at)
				):
					return at
	return Vector2.INF


func _foe(at: Vector2) -> CharacterBody2D:
	## Offline the host is body "1". This body is the other player the tower shoots.
	var body: CharacterBody2D = load("res://Scripts/player/character_body_2d.tscn").instantiate()
	body.name = "2"
	body.position = current_scene.get_node("World").to_local(at)
	body.set_multiplayer_authority(2)
	var cam := body.get_node_or_null("Camera2D") as Camera2D
	if cam:
		cam.enabled = false
	current_scene.get_node("World").add_child(body)
	body.set_physics_process(false)
	return body
