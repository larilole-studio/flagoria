## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")

var _map: TileMap
var _mobs: MobSpawner
var _health: PlayerHealth
var _camp: Vector2i


func run() -> void:
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	_mobs = current_scene.get_node("World/Mobs")
	_health = hero().get_node("Health")
	_mobs.set_physics_process(false)
	_mobs.clear_mobs()
	if not await _walk_to_camp():
		printerr("mob_progression: no reachable camp")
		done(false)
		return
	done(await _early() and await _late())


func _walk_to_camp() -> bool:
	var start := _map.local_to_map(hero().position)
	for radius in range(10, 23):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell := start + Vector2i(dx, dy)
				if not _camp_clear(cell):
					continue
				var route := Walk.route(_map, start, cell, 1)
				if route.is_empty():
					continue
				_camp = cell
				step("walk to the camp")
				for next in route.slice(1):
					if not await Walk.walk(self, _map, hero(), next):
						return false
				return true
	return false


func _camp_clear(cell: Vector2i) -> bool:
	for y in range(-1, 4):
		for x in range(-4, 2):
			if not MobSpawner.is_home_cell(_map, cell + Vector2i(x, y), MobCatalog.HOME_GRASS):
				return false
	return true


func _pack(prefix: String) -> Array[Mob]:
	var out: Array[Mob] = []
	for x in [-1, 0, 1]:
		var mob := _spawn_slime("%s_%d" % [prefix, x + 1], _camp + Vector2i(x, 3), x)
		if mob != null:
			out.append(mob)
	return out


func _spawn_slime(id: String, cell: Vector2i, seed_value: int) -> Mob:
	return _mobs.spawn_on_land(
		{"name": id, "type": MobCatalog.SLIME, "pos": _map.map_to_local(cell), "seed": seed_value}
	)


func _walls(open_side: bool) -> Array:
	var walls := []
	for y in range(-1, 2):
		for x in range(-1, 2):
			var offset := Vector2i(x, y)
			if offset == Vector2i.ZERO or (open_side and offset == Vector2i.RIGHT):
				continue
			walls.append([_camp + offset, 1, offset == Vector2i.DOWN, 3])
	return walls


func _early() -> bool:
	root.get_node("DayNight").match_seconds = 0.0
	_health.set_health_now(6)
	step("an early pack takes two half-hearts from the unwalled hero")
	if _pack("exposed").size() != 3 or not await wait_until(func(): return _health.health == 4, 4):
		printerr("mob_progression: the exposed hero did not take an early hit")
		return false
	await snapshot("early-unwalled")
	_mobs.clear_mobs()
	_health.set_health_now(6)
	_map.replace_wall_cells_from_host(_walls(false))
	step("the same pack reaches the wall and gate while the hero keeps full health")
	var pack := _pack("covered")
	var wall_y := _map.map_to_local(_camp + Vector2i.DOWN).y
	if pack.size() != 3 or not await wait_until(func(): return pack[1].position.y < wall_y + 12, 4):
		printerr("mob_progression: the pack did not approach the gate")
		return false
	for _frame in 90:
		await physics_frame
		if _health.health != 6:
			printerr("mob_progression: the enclosed hero took damage")
			return false
	await snapshot("early-walled")

	step("open a side lane and watch the pack route around the closed gate")
	_map.replace_wall_cells_from_host(_walls(true))
	if not await wait_until(func(): return _health.health < 6, 6):
		printerr("mob_progression: the pack did not find the side opening")
		return false
	await snapshot("early-detour")
	_mobs.clear_mobs()
	_map.replace_wall_cells_from_host([])
	return true


func _late() -> bool:
	root.get_node("DayNight").match_seconds = 900.0
	_health.set_health_now(6)
	step("a pack still takes two half-hearts from the unwalled hero at 900 seconds")
	if (
		_pack("late_exposed").size() != 3
		or not await wait_until(func(): return _health.health == 4, 4)
	):
		printerr("mob_progression: the exposed hero did not take a late hit")
		return false
	await snapshot("late-unwalled")
	_mobs.clear_mobs()
	_health.set_health_now(6)
	var tower := StructurePlacer.load_named(DefenseStats.WOOD)
	if _map.place_structure(tower, _camp + Vector2i(-3, 1), 1) < 0:
		printerr("mob_progression: the late tower could not be placed")
		return false
	await physics_frame
	var points: Points = current_scene.get_node("Points")
	var awards: Array[int] = []
	points.total_changed.connect(
		func(peer: int, _total: int, amount: int, reason: String) -> void:
			if peer == 1 and reason == "mob_kill":
				awards.append(amount)
	)
	step("a late tower clears routine mobs and credits each kill to its owner")
	var guns: TowerGuns = current_scene.get_node("World/TowerGuns")
	for i in 3:
		if _spawn_slime("late_%d" % i, _camp + Vector2i(-3, 3), i) == null:
			return false
		if i == 0:
			if not await wait_until(
				func():
					return guns.arrows.any(
						func(arrow): return arrow.in_flight() and arrow.elapsed >= 0.18
					),
				4
			):
				printerr("mob_progression: late tower did not shoot")
				return false
			await snapshot("late-tower-firing")
		if not await wait_until(func(): return awards.size() == i + 1, 6):
			printerr("mob_progression: late kill awards ", awards)
			return false
	await snapshot("late-tower-scoring")
	return awards == [5, 5, 5]
