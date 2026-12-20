## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const COUNT := 9
const SAMPLE_SECONDS := 30
const SPEEDUP := 3.0
const NEAR_DISTANCE := 16.0


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var spawner: MobSpawner = current_scene.get_node("World/Mobs")
	spawner.set_physics_process(false)
	spawner.clear_mobs()
	# Sample wandering without tower fire removing members of the group.
	current_scene.get_node("World/TowerGuns").set_physics_process(false)
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var site := _grass_site(map, origin)
	if site == Vector2i.MAX:
		_fail("mob wander: no clear grass fixture")
		return
	# Keep the hero out of chase range, but leave the home areas in the viewport.
	hero().global_position = _center(map, site) + Vector2(216, 0)
	step("spawn a three-by-three group at distinct home anchors")
	var mobs := _spawn_group(spawner, map, site)
	await snapshot("wander-start")
	step("sample mob spacing once per simulated second")
	var result := await _sample(mobs)
	await snapshot("wander-spread")
	print("WANDER_METRIC ", JSON.stringify(result))
	done(
		(
			result["inside"]
			and result["paused_mobs"] == COUNT
			and result["radii"] > 1
			and result["mean_nearest_px"] >= NEAR_DISTANCE
		)
	)


func _spawn_group(spawner: MobSpawner, map: TileMap, site: Vector2i) -> Array[Mob]:
	var mobs: Array[Mob] = []
	var factory: MultiplayerSpawner = spawner.get_node("MultiplayerSpawner")
	for y in range(-1, 2):
		for x in range(-1, 2):
			var i := mobs.size()
			var mob := (
				(
					factory
					. spawn(
						{
							"name": "wander_%d" % i,
							"type": MobCatalog.SLIME,
							"pos": _center(map, site + Vector2i(x, y)),
							"seed": hash(Vector2i(11, i)),
						}
					)
				)
				as Mob
			)
			mobs.append(mob)
	return mobs


func _sample(mobs: Array[Mob]) -> Dictionary:
	var original_scale := Engine.time_scale
	Engine.time_scale = SPEEDUP
	var ticks := int(Engine.physics_ticks_per_second / SPEEDUP)
	var close_pairs := 0
	var nearest_sum := 0.0
	var inside := true
	var radii := {}
	var walked := {}
	var paused := {}
	for _second in SAMPLE_SECONDS:
		for _tick in ticks:
			await physics_frame
		for i in mobs.size():
			var mob := mobs[i]
			# The same fixture also runs against builds with the old shared cap.
			var radius := float(
				mob.get("wander_radius") if "wander_radius" in mob else Mob.WANDER_RADIUS
			)
			radii[radius] = true
			inside = inside and mob.position.distance_to(mob.home) <= radius + 0.01
			if mob.state == Mob.State.WALK:
				walked[i] = true
			elif mob.state == Mob.State.IDLE and walked.has(i):
				paused[i] = true
			var nearest := INF
			for j in mobs.size():
				if i == j:
					continue
				var distance := mob.position.distance_to(mobs[j].position)
				nearest = minf(nearest, distance)
				if j > i and distance < NEAR_DISTANCE:
					close_pairs += 1
			nearest_sum += nearest
	Engine.time_scale = original_scale
	return {
		"mobs": mobs.size(),
		"samples": SAMPLE_SECONDS,
		"pair_samples": SAMPLE_SECONDS * mobs.size() * (mobs.size() - 1) / 2,
		"mean_nearest_px": nearest_sum / (SAMPLE_SECONDS * mobs.size()),
		"close_pairs": close_pairs,
		"inside": inside,
		"radii": radii.size(),
		"paused_mobs": paused.size(),
	}


func _center(map: TileMap, cell: Vector2i) -> Vector2:
	return map.to_global(map.map_to_local(cell))


func _grass_site(map: TileMap, origin: Vector2i) -> Vector2i:
	var best := Vector2i.MAX
	var score := 0
	for y in range(-16, 17):
		for x in range(-16, 17):
			var candidate := origin + Vector2i(x, y)
			if not _clear_spawn_patch(map, candidate):
				continue
			var clear := 0
			for dy in range(-5, 6):
				for dx in range(-5, 6):
					var cell := candidate + Vector2i(dx, dy)
					if MobSpawner.is_home_cell(map, cell, MobCatalog.HOME_GRASS):
						clear += 1
			if clear > score:
				best = candidate
				score = clear
	return best


func _clear_spawn_patch(map: TileMap, center: Vector2i) -> bool:
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell := center + Vector2i(x, y)
			if (
				not map.is_drawn(cell)
				or not MobSpawner.is_home_cell(map, cell, MobCatalog.HOME_GRASS)
			):
				return false
	return true
