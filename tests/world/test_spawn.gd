extends "res://tests/helpers/test_helpers.gd"
## Player spawn on reachable land (Scripts/world/spawn_finder.gd resolve_player_spawn).

const PeerWorldFixture := preload("res://tests/helpers/peer_world_fixture.gd")

const MAIN_SCENE := preload("res://flagoria_main.tscn")


func _test_spawn_on_land() -> int:
	print("-- test_spawn_on_land")
	var cases = [
		{
			"name": "default_seeds",
			"alt": 2,
			"moist": 7,
			"temp": 12,
			"items": 17,
			"water": 0.2,
			"sand": 0.25
		},
		{
			"name": "high_water",
			"alt": 2,
			"moist": 7,
			"temp": 12,
			"items": 17,
			"water": 0.45,
			"sand": 0.5
		},
		{
			"name": "seed_set_b",
			"alt": 99,
			"moist": 101,
			"temp": 103,
			"items": 107,
			"water": 0.2,
			"sand": 0.25
		},
		{
			"name": "seed_set_c_high_water",
			"alt": 4242,
			"moist": 5252,
			"temp": 6262,
			"items": 7272,
			"water": 0.4,
			"sand": 0.48
		},
	]
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	if world == null:
		printerr("FAIL: World/worldMap missing")
		return 1

	for case in cases:
		var params = _pre_biome_defaults()
		params.altitude_seed = case["alt"]
		params.moisture_seed = case["moist"]
		params.temperature_seed = case["temp"]
		params.items_seed = case["items"]
		params.water_max_alt = case["water"]
		params.sand_max_alt = case["sand"]
		world.apply_map_params(params)
		var cell: Vector2i = world.resolve_player_spawn()
		if not world.is_walkable_land(cell):
			printerr("FAIL spawn_on_land case=%s cell=%s not walkable land" % [case["name"], cell])
			fail += 1
			continue
		var neighbors: int = world.count_walkable_neighbors(cell)
		if neighbors < 1:
			printerr(
				(
					"FAIL spawn_on_land case=%s cell=%s has zero walkable neighbors"
					% [case["name"], cell]
				)
			)
			fail += 1
			continue
		world.apply_map_params(params)
		var again: Vector2i = world.resolve_player_spawn()
		if again != cell:
			printerr(
				(
					"FAIL spawn_on_land case=%s nondeterministic first=%s second=%s"
					% [case["name"], cell, again]
				)
			)
			fail += 1
			continue
		print("PASS spawn_on_land case=%s cell=%s neighbors=%s" % [case["name"], cell, neighbors])

	scene.queue_free()
	return fail


func _test_spawn_reachable() -> int:
	## The spawn cell is clear ground (no tree, bush or stones) and the player
	## can walk from it to at least SPAWN_MIN_REACHABLE clear cells. Seed 7 with
	## biomes on used to spawn on a single sand cell surrounded by water. Seeds
	## 11, 42 and 99 are pinned by #360; high-water seeds 1, 3 and 33 used to
	## fall back inside max_radius 96.
	print("-- test_spawn_reachable")
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	var need: int = world.SPAWN_MIN_REACHABLE
	var cases := [[7, 0.003], [11, 0.003], [42, 0.003], [99, 0.003]]
	for biome_frequency in [0.003, 0.0]:
		for seed_value in range(1, 51):
			cases.append([seed_value, biome_frequency])
	var fail := 0
	for case in cases:
		world.apply_map_params(_spawn_params(case[0], case[1]))
		var cell: Vector2i = world.resolve_player_spawn()
		var label := "seed=%s biomes=%s cell=%s" % [case[0], case[1] > 0.0, cell]
		if not world.is_clear_ground(cell):
			printerr("FAIL spawn_reachable %s is not clear ground" % label)
			fail += 1
			continue
		var reach: int = world.reachable_clear_cells(cell, need).size()
		if reach < need:
			printerr("FAIL spawn_reachable %s reaches %s cells, need %s" % [label, reach, need])
			fail += 1
	# High water: sparse land used to leave a pocket under 200 inside radius 96.
	for seed_value in [1, 3, 33]:
		var params := _spawn_params(seed_value, 0.003)
		params.water_max_alt = 0.45
		params.sand_max_alt = 0.5
		world.apply_map_params(params)
		var hw_cell: Vector2i = world.resolve_player_spawn()
		var hw_label := "high_water seed=%s cell=%s" % [seed_value, hw_cell]
		if not world.is_clear_ground(hw_cell):
			printerr("FAIL spawn_reachable %s is not clear ground" % hw_label)
			fail += 1
			continue
		var hw_reach: int = world.reachable_clear_cells(hw_cell, need).size()
		if hw_reach < need:
			printerr(
				"FAIL spawn_reachable %s reaches %s cells, need %s" % [hw_label, hw_reach, need]
			)
			fail += 1
		if SpawnFinder.last_fallback_size != -1:
			printerr(
				(
					"FAIL spawn_reachable %s fell back (size %s)"
					% [hw_label, SpawnFinder.last_fallback_size]
				)
			)
			fail += 1
	if fail == 0:
		print(
			(
				"PASS test_spawn_reachable (%s maps + 3 high-water, %s+ cells each)"
				% [cases.size(), need]
			)
		)
	scene.queue_free()
	return fail


func _test_spawn_fallback_warns() -> int:
	## When no clear pocket of SPAWN_MIN_REACHABLE cells exists inside the
	## search radius, resolve_player_spawn keeps the largest pocket and records
	## last_fallback_size (and push_warning). Radius 0 forces that path.
	print("-- test_spawn_fallback_warns")
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	world.apply_map_params(_spawn_params(1, 0.003))
	var cell: Vector2i = SpawnFinder.resolve_player_spawn(world, Vector2i(0, 0), 0)
	var size: int = SpawnFinder.last_fallback_size
	if size < 0:
		printerr(
			"FAIL spawn_fallback_warns: last_fallback_size %s, want a recorded fallback" % size
		)
		scene.queue_free()
		return 1
	if size >= SpawnFinder.SPAWN_MIN_REACHABLE:
		printerr("FAIL spawn_fallback_warns: fallback size %s at %s met the bar" % [size, cell])
		scene.queue_free()
		return 1
	print("PASS test_spawn_fallback_warns (fallback size %s at %s)" % [size, cell])
	scene.queue_free()
	return 0


func _test_spawn_radius_no_overlap() -> int:
	## Six players joining at once, then all respawning at once (and again
	## while half stand around the spawn) each get a spot: clear walkable
	## ground, within SPAWN_RADIUS of the spawn point, and no two collision
	## boxes overlap.
	print("-- test_spawn_radius_no_overlap")
	var fail := 0
	await process_frame
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	var radius: float = world.SPAWN_RADIUS
	for seed_value in [11, 42, 99]:
		world.apply_map_params(_spawn_params(seed_value, 0.003))
		var cell: Vector2i = world.resolve_player_spawn()
		var origin: Vector2 = world.map_to_local(cell)
		var players: Array = []
		for peer_id in range(2, 8):
			scene.add_player(peer_id)
			players.append(scene.get_node("World/%s" % peer_id))
		var check := func(stage: String) -> int:
			var bad := 0
			for i in players.size():
				var p = players[i]
				var label := "seed=%s %s player %s at %s" % [seed_value, stage, p.name, p.position]
				if not world.is_clear_ground(world.local_to_map(p.position)):
					printerr("FAIL spawn_radius %s not on clear walkable ground" % label)
					bad += 1
				if p.position.distance_to(origin) > radius:
					printerr(
						(
							"FAIL spawn_radius %s is %s px from the spawn, radius %s"
							% [label, p.position.distance_to(origin), radius]
						)
					)
					bad += 1
				var box: Rect2 = _body_rect(p)
				for j in range(i + 1, players.size()):
					if box.intersects(_body_rect(players[j])):
						printerr(
							(
								"FAIL spawn_radius %s overlaps player %s at %s"
								% [label, players[j].name, players[j].position]
							)
						)
						bad += 1
			return bad
		fail += check.call("join")
		var joined: Array[Vector2] = []
		for p in players:
			joined.append(p.position)
		if players[0].position != origin:
			printerr(
				(
					"FAIL spawn_radius seed=%s first player at %s, not the spawn %s"
					% [seed_value, players[0].position, origin]
				)
			)
			fail += 1
		# Everyone dies on the same spot and respawns on the same frame.
		for p in players:
			p.health.set_health_now(0)
			p.position = origin
		for p in players:
			p.health.respawn()
		fail += check.call("respawn all")
		var respawned: Array[Vector2] = []
		for p in players:
			respawned.append(p.position)
		if respawned != joined:
			printerr(
				(
					"FAIL spawn_radius seed=%s respawn spots %s differ from join spots %s"
					% [seed_value, respawned, joined]
				)
			)
			fail += 1
		# Half die and respawn while the others still stand on the first spots.
		for i in range(0, players.size(), 2):
			players[i].health.set_health_now(0)
		for i in range(0, players.size(), 2):
			players[i].health.respawn()
		fail += check.call("respawn half")
		for p in players:
			p.free()
		if fail == 0:
			print("PASS spawn_radius seed=%s spawn=%s spots=%s" % [seed_value, cell, joined])

	scene.queue_free()
	if fail == 0:
		print("PASS test_spawn_radius_no_overlap")
	return fail


func _test_spawn_full_area_searches_outward() -> int:
	## With every spot in the radius taken, a player gets the nearest free
	## spot beyond it; with every spot of the usual search taken too, the
	## search keeps going outward to a free spot instead of the spawn point.
	print("-- test_spawn_full_area_searches_outward")
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	world.apply_map_params(_spawn_params(42, 0.003))
	var cell: Vector2i = world.resolve_player_spawn()
	var origin: Vector2 = world.map_to_local(cell)
	var spots: Array[Vector2] = world.spawn_spots(cell)
	var inside: Array[Vector2] = []
	var outside := Vector2.INF
	for spot in spots:
		if spot.distance_to(origin) <= world.SPAWN_RADIUS:
			inside.append(spot)
		elif outside == Vector2.INF:
			outside = spot
	var full_radius: Vector2 = world.free_spawn_position(cell, inside)
	if full_radius != outside or full_radius.distance_to(origin) <= world.SPAWN_RADIUS:
		printerr(
			(
				"FAIL spawn_full_area full radius -> %s, want nearest outside %s"
				% [full_radius, outside]
			)
		)
		fail += 1
	# Every spot the usual search walks is taken: the search keeps going to a
	# reachable spot clear of all of them, not back to the spawn point. Which
	# spot that is depends on the map: the wider search can reach nearer
	# cells by a longer path round water, so only its properties are checked.
	var beyond: Array[Vector2] = world.spawn_spots(cell, spots.size() * 50)
	var all_taken: Vector2 = world.free_spawn_position(cell, spots)
	var want := "a reachable clear spot away from all %s taken" % spots.size()
	if (
		all_taken not in beyond
		or all_taken == origin
		or not world.is_clear_ground(world.local_to_map(all_taken))
		or not _clear_of_all(all_taken, spots, world.SPAWN_CLEARANCE)
	):
		printerr(
			(
				"FAIL spawn_full_area %s spots taken -> %s, want %s (spawn %s)"
				% [spots.size(), all_taken, want, origin]
			)
		)
		fail += 1
	scene.queue_free()
	if fail == 0:
		print(
			(
				"PASS test_spawn_full_area_searches_outward (%s in radius, next free %s)"
				% [inside.size(), all_taken]
			)
		)
	return fail


func _clear_of_all(at: Vector2, taken: Array[Vector2], clearance: float) -> bool:
	for other in taken:
		if at.distance_to(other) < clearance:
			return false
	return true


func _test_spawn_late_join() -> int:
	## Peers joining one by one, each its own process: every joiner stands on
	## the spot the server picked for it once the map arrives, and no two
	## players overlap. (A client used to place its own player from its stale
	## copies of the others, and the owner's position wins.) Then every player
	## dies in one frame and the server sends the batch to spots apart, where
	## each then stands.
	## Once on a dedicated server with four joiners, once on a listen host
	## with three.
	print("-- test_spawn_late_join")
	var fail := 0
	await process_frame
	fail += await _spawn_session("dedicated", 4)
	fail += await _spawn_session("host", 3)
	if fail == 0:
		print("PASS test_spawn_late_join")
	return fail


func _test_spawn_presets_and_starter_wood() -> int:
	print("-- test_spawn_presets_and_starter_wood")
	var map_gen := root.get_node("MapGen")
	var previous: MapGenParams = map_gen.params
	var failures := 0
	for scenario in [[11, 0, 0], [42, 1, 2], [99, 2, 3], [42, 1, 1], [42, 3, -1]]:
		var params := MapGenParams.make_world_defaults()
		params.set_island_size(scenario[1])
		params.spawn_biome = scenario[2]
		params.altitude_seed = scenario[0]
		params.moisture_seed = scenario[0] + 1
		params.temperature_seed = scenario[0] + 2
		params.items_seed = scenario[0] + 3
		params.biome_seed = scenario[0] + 4
		# Force a fallback grove with every natural wood source off.
		var force_grove: bool = scenario[2] == 1 or scenario[1] == 3
		if force_grove:
			params.bush_min_chance = 2.0
			params.tree_min_chance = 2.0
			params.pine_min_chance = 2.0
			params.swamp_bush_min_chance = 2.0
		var scene = MAIN_SCENE.instantiate()
		root.add_child(scene)
		await process_frame
		if PeerWorldFixture.open(scene, params, _free_udp_port()) != OK:
			printerr("FAIL spawn_presets_and_starter_wood: could not host")
			failures += 1
		else:
			var world = scene.get_node("World/worldMap")
			var spawn: Vector2i = world.resolve_player_spawn()
			var found_wood := false
			for stand: Vector2i in world.reachable_clear_cells(spawn, 113):
				if absi(stand.x - spawn.x) + absi(stand.y - spawn.y) > 7:
					continue
				for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
					var plant: InteractableType = world.choppable(stand + offset)
					if plant != null and plant.amount_of(Inventory.WOOD) > 0:
						found_wood = true
			var beyond := Vector2i([513, 769, 1025, 769][scenario[1]], 0)
			if (
				(scenario[2] >= 0 and world.biome_at(spawn) != scenario[2])
				or not found_wood
				or world.archipelago_island_radius != [40, 52, 64, 52][scenario[1]]
				or world.archipelago_spacing != [80, 112, 144, 112][scenario[1]]
				or not world.is_open_sea(beyond)
			):
				printerr(
					(
						"FAIL spawn_presets_and_starter_wood: case %s spawn=%s biome=%s wood=%s"
						% [scenario, spawn, world.biome_at(spawn), found_wood]
					)
				)
				failures += 1
			if force_grove:
				var round_trip := MapGenParams.new()
				round_trip.from_dict(
					JSON.parse_string(JSON.stringify(scene.world_params.to_dict()))
				)
				world.apply_map_params(round_trip)
				world.generate_chunk(world.map_to_local(spawn))
				if scenario[1] == 3 and round_trip.island_size_choice() != 3:
					printerr("FAIL spawn_presets_and_starter_wood: Home Island did not round-trip")
					failures += 1
				if round_trip.starter_grove.is_empty():
					printerr("FAIL spawn_presets_and_starter_wood: no persisted fallback grove")
					failures += 1
				else:
					var coordinates := round_trip.starter_grove
					var tree: InteractableType = world.choppable(
						Vector2i(coordinates[0], coordinates[1])
					)
					if tree == null or tree.amount_of(Inventory.WOOD) == 0:
						printerr("FAIL spawn_presets_and_starter_wood: grove did not regenerate")
						failures += 1
		scene.queue_free()
		await process_frame
		root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	map_gen.params = previous
	if failures == 0:
		print("PASS test_spawn_presets_and_starter_wood")
	return failures


func _test_home_island_width() -> int:
	print("-- test_home_island_width")
	const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	var scene = MAIN_SCENE.instantiate()
	root.add_child(scene)
	var world: TileMap = scene.get_node("World/worldMap")
	var failures := 0
	for seed_value in [11, 42, 99]:
		var params := MapGenParams.make_world_defaults()
		params.altitude_seed = seed_value
		params.moisture_seed = seed_value + 1
		params.temperature_seed = seed_value + 2
		params.items_seed = seed_value + 3
		params.biome_seed = seed_value + 4
		world.apply_map_params(params)
		var spawn: Vector2i = world.resolve_player_spawn()
		var centre := Vector2i(world.archipelago_centre(Vector2i.ZERO).round())
		# Flood the landmass from the actual spawn, ignoring foliage. Stop if
		# it already exceeds the width budget.
		var bounds := Rect2i(spawn, Vector2i.ONE)
		var land := {spawn: true}
		var queue: Array[Vector2i] = [spawn]
		var head := 0
		while head < queue.size() and maxi(bounds.size.x, bounds.size.y) <= 80:
			var cell := queue[head]
			head += 1
			bounds = bounds.expand(cell).expand(cell + Vector2i.ONE)
			for direction in STEPS:
				var next: Vector2i = cell + direction
				if not land.has(next) and world.predict_cell(next)[0] != TileCatalog.WATER:
					land[next] = true
					queue.append(next)
		print("home island seed %d: %d x %d tiles" % [seed_value, bounds.size.x, bounds.size.y])
		if (
			not land.has(centre)
			or mini(bounds.size.x, bounds.size.y) < 60
			or maxi(bounds.size.x, bounds.size.y) > 80
		):
			printerr(
				"FAIL home_island_width: seed %d has wrong spawn or landmass size" % seed_value
			)
			failures += 1
	scene.queue_free()
	if failures == 0:
		print("PASS test_home_island_width")
	return failures


func _test_default_starter_supply() -> int:
	print("-- test_default_starter_supply")
	var map_gen := root.get_node("MapGen")
	var previous: MapGenParams = map_gen.params
	var failures := 0
	var first := {}
	for scenario in [[11, false], [42, false], [99, false], [42, false], [42, true]]:
		var seed_value: int = scenario[0]
		var load_existing: bool = scenario[1]
		var params := MapGenParams.make_world_defaults()
		params.altitude_seed = seed_value
		params.moisture_seed = seed_value + 1
		params.temperature_seed = seed_value + 2
		params.items_seed = seed_value + 3
		params.biome_seed = seed_value + 4
		if load_existing:
			var save_name := "starter_supply_existing"
			var path := MapSave.path_for(save_name)
			if map_gen.save_world(WorldSave.new(params), save_name)["error"] != "":
				printerr("FAIL starter supply: could not write the existing world fixture")
				failures += 1
				continue
			var error: String = map_gen.load_map_inputs(path)
			DirAccess.remove_absolute(path)
			if error != "":
				printerr("FAIL starter supply: could not load the existing world fixture")
				failures += 1
				continue
			params = map_gen.params
		var scene = MAIN_SCENE.instantiate()
		root.add_child(scene)
		if PeerWorldFixture.open(scene, params, _free_udp_port()) != OK:
			printerr("FAIL starter supply: could not host seed %d" % seed_value)
			failures += 1
		elif load_existing:
			if scene.world_params.to_dict() != params.to_dict():
				printerr("FAIL starter supply: existing world generation inputs changed")
				failures += 1
		else:
			var world: TileMap = scene.get_node("World/worldMap")
			var spawn: Vector2i = world.resolve_player_spawn()
			var nearby := _starter_supply_nearby(world, spawn)
			var placer := ConstructionPlacer.new(world)
			var mines: Array[Vector2i] = []
			var sawmills: Array[Vector2i] = []
			for cell: Vector2i in nearby:
				if placer.can_place_geometry(BuildCosts.MINE, [cell]).is_empty():
					mines.append(cell)
				if placer.can_place_geometry(BuildCosts.SAWMILL, [cell]).is_empty():
					sawmills.append(cell)
			var separate_sites := _starter_supply_sites_fit(placer, mines, sawmills)
			var trees := {}
			for cell: Vector2i in nearby:
				for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
					if world.has_tree(cell + offset, true):
						trees[cell + offset] = true
			var reach: int = world.reachable_clear_cells(spawn).size()
			print(
				(
					"starter supply seed %d: %d trees, %d mine sites, %d sawmill sites, reach=%d"
					% [seed_value, trees.size(), mines.size(), sawmills.size(), reach]
				)
			)
			if trees.size() < 10 or not separate_sites or reach < 200:
				printerr("FAIL starter supply: seed %d has an incomplete opening" % seed_value)
				failures += 1
			var current: Dictionary = scene.world_params.to_dict()
			if first.has(seed_value) and first[seed_value] != current:
				printerr("FAIL starter supply: seed %d changed on repeat" % seed_value)
				failures += 1
			first[seed_value] = current
		scene.queue_free()
		await process_frame
		root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	map_gen.params = previous
	return failures


func _starter_supply_sites_fit(
	placer: ConstructionPlacer, mines: Array[Vector2i], sawmills: Array[Vector2i]
) -> bool:
	for mine in mines:
		var mine_cells := placer.footprint_of(BuildCosts.MINE, mine)
		mine_cells.append(mine)
		for sawmill in sawmills:
			var sawmill_cells := placer.footprint_of(BuildCosts.SAWMILL, sawmill)
			sawmill_cells.append(sawmill)
			if not sawmill_cells.any(func(cell: Vector2i) -> bool: return mine_cells.has(cell)):
				return true
	return false


func _starter_supply_nearby(world: TileMap, spawn: Vector2i) -> Dictionary:
	var seen := {spawn: 0}
	var queue: Array[Vector2i] = [spawn]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		if seen[cell] == 12:
			continue
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = cell + offset
			if not seen.has(next) and world.is_clear_ground(next):
				seen[next] = seen[cell] + 1
				queue.append(next)
	return seen
