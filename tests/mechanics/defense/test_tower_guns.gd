extends "res://tests/helpers/test_helpers.gd"
## Defense towers (#37). One host-owned wooden tower, TowerGuns.tick by hand
## with physics ticks off to check release, arrival and cooldown independently.
## PlayerHealth invulnerability is disabled in this fixture.


func _guns(
	label: String, tower_kind := DefenseStats.WOOD, lane_cells := 4, lane_direction := Vector2i.ZERO
) -> Dictionary:
	## {scene, world, guns, id, centre} with a host-owned tower_wood on clear
	## land, or {} after a FAIL line.
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var guns: TowerGuns = scene.get_node("World/TowerGuns")
	guns.set_physics_process(false)
	var world = scene.get_node("World/worldMap")
	var structure: Structure = StructurePlacer.load_named(tower_kind)
	for sv in [11, 42, 99]:
		world.apply_map_params(_spawn_params(sv, 0.0))
		world.generate_chunk(Vector2(0, 0))
		for cell: Vector2i in world.get_used_cells(0):
			var cells: Array = StructurePlacer.footprint(structure, cell).keys()
			if not cells.all(
				func(c): return world.get_cell_source_id(0, c) != -1 and world.predicted_clear(c)
			):
				continue
			# tower_wood's flag is one cell north of the anchor. The shot needs
			# clear land just outside the ring, so the wall test has a corridor.
			var flag_guess: Vector2i = cell + Vector2i(0, -1)
			var step := Vector2i.ZERO
			for candidate in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				if lane_direction != Vector2i.ZERO and candidate != lane_direction:
					continue
				var open := true
				for i in range(2, lane_cells + 1):
					if not world.predicted_clear(flag_guess + candidate * i):
						open = false
						break
				if open:
					step = candidate
					break
			if step == Vector2i.ZERO:
				continue
			var id: int = world.place_structure(structure, cell, 1)
			var flag: Vector2i = world._structures.towers()[id][0]
			return {
				"scene": scene,
				"world": world,
				"guns": guns,
				"id": id,
				"centre": world.to_global(world.map_to_local(flag)),
				"flag": flag,
				"dir": Vector2(step),
			}
	printerr("FAIL %s: no clear tower spot near the origin on seeds 11, 42, 99" % label)
	scene.queue_free()
	return {}


func _body(t: Dictionary, peer: int, offset: Vector2) -> CharacterBody2D:
	var body := _contact_player(t["scene"].get_node("World"))
	body.name = str(peer)
	body.global_position = t["centre"] + offset
	var health: PlayerHealth = body.get_node("Health")
	health.invulnerable_time = 0.0
	return body


func _health(body: Node) -> int:
	return (body.get_node("Health") as PlayerHealth).health


func _test_defense_survey_pixels() -> int:
	print("-- test_defense_survey_pixels")
	var radius := 80
	var ring := DefenseSurveyArt.range_image(radius)
	var centre := radius + DefenseSurveyArt.TICK_LENGTH
	var outer := centre + radius
	var light := DefenseSurveyArt.STONE_LIGHT.to_rgba32()
	var dark := DefenseSurveyArt.STONE_DARK.to_rgba32()
	var ring_ok := (
		ring.get_pixel(outer, centre + 5).to_rgba32() == dark
		and ring.get_pixel(outer, centre + 6).to_rgba32() == light
		and ring.get_pixel(outer - 1, centre + 5).a == 0.0
		and ring.get_pixel(outer + 1, centre + 5).a == 0.0
		and ring.get_pixel(outer + 2, centre).to_rgba32() == light
		and ring.get_pixel(outer + 3, centre).to_rgba32() == dark
	)
	var east := DefenseSurveyArt.bolt_image(0)
	var north := DefenseSurveyArt.bolt_image(6)
	var tip := DefenseSurveyArt.BOLT_HALF_SIZE
	var silver := DefenseSurveyArt.SILVER.to_rgba32()
	var shaft := DefenseSurveyArt.SHAFT.to_rgba32()
	var bolts_ok := (
		east.get_pixel(tip, tip).to_rgba32() == silver
		and east.get_pixel(tip - 6, tip).to_rgba32() == shaft
		and east.get_pixel(tip + 1, tip).a == 0.0
		and north.get_pixel(tip, tip).to_rgba32() == silver
		and north.get_pixel(tip, tip + 6).to_rgba32() == shaft
		and north.get_pixel(tip, tip - 1).a == 0.0
	)
	if not ring_ok or not bolts_ok:
		printerr("FAIL defense_survey_pixels: dither, line width, ticks or bolt orientation")
	return 0 if ring_ok and bolts_ok else 1


func _test_tower_arrow_flight() -> int:
	print("-- test_tower_arrow_flight")
	var short := TowerGuns.Arrow.new(1, Vector2(4, 8), Vector2(34, 8))
	var long := TowerGuns.Arrow.new(2, Vector2(4, 8), Vector2(64, 8))
	var passed := short.position == Vector2(4, 8) and long.position == short.position
	passed = not short.advance(0.1) and short.position == Vector2(19, 8) and passed
	passed = short.advance(0.1) and short.position == Vector2(34, 8) and passed
	passed = not long.advance(0.2) and long.position == Vector2(34, 8) and passed
	passed = long.advance(0.2) and long.position == Vector2(64, 8) and passed
	var capped := TowerGuns.Arrow.new(3, Vector2.ZERO, Vector2(600, 0))
	passed = not capped.advance(4.0) and capped.position == Vector2(450, 0) and passed
	passed = is_equal_approx(capped.elapsed, 3.0) and passed
	passed = is_equal_approx(TowerGuns.TIMING.impact_seconds, 0.16) and passed
	if not passed:
		printerr("FAIL tower_arrow_flight: launch, travel, flight limit or impact timing")
	return 0 if passed else 1


func _mob(t: Dictionary, kind: String, distance: float) -> Mob:
	var mob: Mob = load(MobSpawner.MOB_SCENE_PATH).instantiate()
	mob.setup(kind, t["centre"] + t["dir"] * distance, 11)
	t["scene"].get_node("World/Mobs").add_child(mob)
	mob.set_physics_process(false)
	return mob


func _soldier(t: Dictionary, owner: int, distance: float) -> Soldier:
	var soldier: Soldier = load(Soldier.SOLDIER_SCENE).instantiate()
	(
		soldier
		. setup_soldier(
			{
				"owner": owner,
				"pos": t["centre"] + t["dir"] * distance,
				"hp": 4,
			}
		)
	)
	t["scene"].get_node("World/Soldiers").add_child(soldier)
	soldier.set_physics_process(false)
	return soldier


func _test_tower_guns_enemy_soldiers() -> int:
	print("-- test_tower_guns_enemy_soldiers")
	var t := _guns("tower_guns_enemy_soldiers")
	if t.is_empty():
		return 1
	var friendly := _soldier(t, 1, 32.0)
	var enemy := _soldier(t, 2, 48.0)
	await physics_frame
	var guns: TowerGuns = t["guns"]
	guns.tick(0.05)
	var correct := friendly.hp == 4 and enemy.hp == 4
	guns.tick(0.35)
	correct = friendly.hp == 4 and enemy.hp == 3 and correct
	t["scene"].queue_free()
	if not correct:
		printerr(
			"FAIL tower_guns_enemy_soldiers: friendly %d and enemy %d HP" % [friendly.hp, enemy.hp]
		)
	return 0 if correct else 1


func _test_upgraded_tower_fire() -> int:
	print("-- test_upgraded_tower_fire")
	var t := _guns("upgraded_tower_fire", DefenseStats.WOOD, 7)
	if t.is_empty():
		return 1
	var dir: Vector2 = t["dir"]
	var enemy := _body(t, 2, dir * 88.0)
	var guns: TowerGuns = t["guns"]
	var upgrades: DefenseUpgrades = t["scene"].get_node("World/DefenseUpgrades")
	var inventory: Inventory = t["scene"].get_node("Inventory")
	inventory.add(Inventory.WOOD, 30)
	inventory.add(Inventory.STONE, 24)
	await physics_frame
	guns.tick(0.05)
	var correct := _health(enemy) == 6 and upgrades.upgrade(t["id"], 1)
	guns.tick(0.05)
	correct = correct and _health(enemy) == 6
	guns.tick(0.60)
	correct = correct and _health(enemy) == 4
	var centre: Vector2 = t["centre"]
	enemy.global_position = centre + dir * 104.0
	await physics_frame
	guns.tick(3.0)
	correct = correct and guns.cooldown_remaining(t["id"]) == 0.0
	correct = upgrades.upgrade(t["id"], 2) and correct
	guns.tick(0.05)
	guns.tick(0.70)
	correct = correct and _health(enemy) == 1
	t["scene"].queue_free()
	if not correct:
		printerr("FAIL upgraded_tower_fire: expected hits for 2 and 3 HP beyond prior ranges")
	return 0 if correct else 1


func _test_ballista_firing_stats() -> int:
	print("-- test_ballista_firing_stats")
	var balance: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://tests/fixtures/combat_balance.json")
	)
	var row: Variant = balance.get("wood_tower_level_3") if balance is Dictionary else null
	var expected_range: Variant = row.get("firing_range_px") if row is Dictionary else null
	if not (expected_range is float or expected_range is int) or expected_range <= 0.0:
		printerr("FAIL ballista_firing_stats: invalid combat balance fixture firing range")
		return 1
	var t := _guns("ballista_firing_stats", DefenseStats.WOOD, 6)
	if t.is_empty():
		return 1
	var inventory: Inventory = t["scene"].get_node("Inventory")
	inventory.add(Inventory.WOOD, 30)
	inventory.add(Inventory.STONE, 24)
	var upgrades: DefenseUpgrades = t["scene"].get_node("World/DefenseUpgrades")
	if not upgrades.upgrade(t["id"], 1) or not upgrades.upgrade(t["id"], 2):
		t["scene"].queue_free()
		return 1
	var dir: Vector2 = t["dir"]
	var enemy := _body(t, 2, dir * 96.0)
	var guns: TowerGuns = t["guns"]
	var health: BuildingHealth = t["scene"].get_node("World/BuildingHealth")
	await physics_frame
	guns.tick(0.05)
	var firing_range := guns.firing_range(DefenseStats.WOOD, 2)
	var correct := (
		guns.firing_range() == 80.0
		and firing_range == float(expected_range)
		and health.hp(t["id"]) == 104
		and _health(enemy) == 6
		and is_equal_approx(guns.cooldown_remaining(t["id"]), 2.4)
	)
	guns.tick(0.60)
	correct = correct and _health(enemy) == 6
	guns.tick(0.05)
	correct = correct and _health(enemy) == 3
	guns.tick(1.85)
	correct = correct and _health(enemy) == 3
	guns.tick(0.65)
	correct = correct and _health(enemy) == 0
	t["scene"].queue_free()
	if not correct:
		printerr(
			(
				"FAIL ballista_firing_stats: reach, damage, cooldown or health (Lv 3 range %s, want %s)"
				% [firing_range, expected_range]
			)
		)
	return 0 if correct else 1


func _test_tower_siege_role() -> int:
	print("-- test_tower_siege_role")
	var t := _guns("tower_siege_role", DefenseStats.WOOD, 5, Vector2i.UP)
	if t.is_empty():
		return 1
	var world: TileMap = t["world"]
	var guns: TowerGuns = t["guns"]
	var upgrades: DefenseUpgrades = t["scene"].get_node("World/DefenseUpgrades")
	var inventory: Inventory = t["scene"].get_node("Inventory")
	inventory.add(Inventory.WOOD, 1050)
	inventory.add(Inventory.STONE, 840)
	var direction: Vector2 = t["dir"]
	var enemy := _body(t, 2, direction * 80.0)
	var cell: Vector2i = t["flag"] + Vector2i(direction) * 4
	world.generate_chunk(world.map_to_local(cell))
	var walls: Array[Vector2i] = [cell]
	var correct: bool = world.place_wall_cells(walls, 2)
	await physics_frame
	await physics_frame
	guns.tick(0.05)
	guns.tick(0.6)
	var early_hp: int = world.wall_hp(cell)
	var siege_hp := -1
	correct = correct and early_hp == 14 and _health(enemy) == 6
	for level in range(1, 15):
		correct = upgrades.upgrade(t["id"], level) and correct
		if level == 5:
			await physics_frame
			await physics_frame
			guns.tick(0.05)
			correct = correct and world.wall_hp(cell) == 14
			guns.tick(0.6)
			siege_hp = world.wall_hp(cell)
			correct = correct and siege_hp == 8 and _health(enemy) == 6
	for upgrade in 10:
		correct = world.upgrade_wall_cell(cell) and correct
	await physics_frame
	await physics_frame
	guns.tick(3.0)
	guns.tick(0.6)
	var late_hp: int = world.wall_hp(cell)
	correct = correct and late_hp == 26 and _health(enemy) == 6
	t["scene"].queue_free()
	await process_frame
	if not correct:
		printerr(
			"FAIL tower_siege_role: wall HP ", [early_hp, siege_hp, late_hp], " want [14, 8, 26]"
		)
	return 0 if correct else 1


func _test_destroyed_tower_stops_firing() -> int:
	print("-- test_destroyed_tower_stops_firing")
	var t := _guns("destroyed_tower_stops_firing")
	if t.is_empty():
		return 1
	var dir: Vector2 = t["dir"]
	var foe := _body(t, 2, dir * 48.0)
	var guns: TowerGuns = t["guns"]
	var health: BuildingHealth = t["scene"].get_node("World/BuildingHealth")
	await physics_frame
	var soldier := _soldier(t, 2, 32.0)
	var wall: Vector2 = t["centre"] + dir * 16.0
	soldier.focus_attack({"building": {"id": t["id"], "position": wall}, "position": wall})
	soldier.think(0.05)
	var correct := health.hp(t["id"]) == 39
	soldier.queue_free()
	guns.tick(0.05)
	correct = correct and _health(foe) == 6 and guns.cooldown_remaining(t["id"]) > 0.0
	correct = (
		health.host_damage(t["id"], 100, StructurePlacer.OWNER_MOBS)
		and guns.cooldown_remaining(t["id"]) == 0.0
		and correct
	)
	await physics_frame
	guns.tick(2.0)
	correct = correct and _health(foe) == 5
	t["scene"].queue_free()
	if not correct:
		printerr("FAIL destroyed_tower_stops_firing: incorrect damage, shot or cooldown")
	return 0 if correct else 1


func _test_tower_guns_hostile_mobs() -> int:
	print("-- test_tower_guns_hostile_mobs")
	var t := _guns("tower_guns_hostile_mobs")
	if t.is_empty():
		return 1
	var dir: Vector2 = t["dir"]
	var owner := _body(t, 1, dir * 10.0)
	var enemy := _body(t, 2, dir * 64.0)
	var trader := _mob(t, MobCatalog.TRADER, 40.0)
	var near := _mob(t, MobCatalog.SLIME, 48.0)
	var far := _mob(t, MobCatalog.SLIME, 112.0)
	var wall: Vector2i = t["flag"] + Vector2i(dir) * 2
	t["world"].generate_chunk(t["world"].map_to_local(wall))
	var blocked: Array[Vector2i] = [wall]
	var placed: bool = t["world"].place_wall_cells(blocked)
	await physics_frame
	var guns: TowerGuns = t["guns"]
	guns.tick(0.05)
	var blocked_hit := not guns.arrows.is_empty()
	t["world"].erase_wall_cells(blocked)
	await physics_frame
	guns.tick(0.05)
	guns.tick(0.35)
	var nearest_hit := near.hp == 1 and trader.hp == 2 and _health(enemy) == 6
	near.queue_free()
	guns.tick(0.05)
	var cooldown_held := _health(enemy) == 6
	far.global_position = t["centre"] + dir * 72.0
	guns.tick(2.0)
	guns.tick(0.45)
	var nearer_player_hit := _health(enemy) == 5 and far.hp == 2
	enemy.queue_free()
	far.global_position = t["centre"] + dir * 112.0
	await process_frame
	guns.tick(2.0)
	var passed := placed and not blocked_hit and nearest_hit and cooldown_held and nearer_player_hit
	passed = passed and far.hp == 2 and _health(owner) == 6
	# A target removed by another attacker leaves the bolt headed to its last position.
	far.global_position = t["centre"] + dir * 64.0
	guns.tick(0.05)
	var launched := guns.arrows.size() == 1
	far.free()
	guns.tick(0.45)
	var finished := guns.arrows.size() == 1 and not guns.arrows[0].in_flight()
	passed = passed and launched and finished
	t["scene"].queue_free()
	if not passed:
		printerr(
			(
				"FAIL tower_guns_hostile_mobs: wall=%s blocked_hit=%s mob_hit=%s cooldown=%s player_hit=%s"
				% [placed, blocked_hit, nearest_hit, cooldown_held, nearer_player_hit]
			)
		)
	return 0 if passed else 1


func _test_tower_guns() -> int:
	## Owner ignored even when closer. Outside range, no shot. Two ticks inside
	## the cooldown drop health once. A wall between the ring and the target
	## suppresses the shot and does not spend the cooldown. Owners 0 and -1
	## do not shoot. Time cost: ~0.4 s.
	print("-- test_tower_guns")
	var game = root.get_node("GameSettings")
	game.tower_range = game.TOWER_RANGE_DEFAULT
	game.tower_damage = game.TOWER_DAMAGE_DEFAULT
	game.tower_cooldown = game.TOWER_COOLDOWN_DEFAULT
	var t := _guns("tower_guns")
	if t.is_empty():
		return 1
	await physics_frame  # the ring's collision is in the space before the first ray
	var fail := 0
	var dir: Vector2 = t["dir"]
	var owner := _body(t, 1, dir * 10.0)
	var enemy := _body(t, 2, dir * 40.0)
	# A real player body is on the terrain layer. The shot must still land.
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(8, 10)
	shape.shape = rect
	enemy.add_child(shape)
	await physics_frame
	var space: PhysicsDirectSpaceState2D = t["scene"].get_world_2d().direct_space_state
	var lead: Vector2 = t["centre"] + dir * TowerGuns.LOS_LEAD
	if AttackAim.clear_shot(space, lead, enemy.global_position):
		printerr("FAIL tower_guns: the target body did not block an unexcluded ray")
		fail += 1
	var guns: TowerGuns = t["guns"]
	guns.tick(0.05)
	if guns.arrows.size() != 1 or guns.arrows[0].position != t["centre"]:
		printerr("FAIL tower_guns: bolt did not launch from the tower flag")
		fail += 1
	guns.tick(0.10)
	enemy.global_position += dir.orthogonal() * 24.0
	guns.tick(0.32)
	if _health(owner) != 6 or _health(enemy) != 6:
		printerr("FAIL tower_guns: sidestepping enemy took damage")
		fail += 1
	enemy.global_position = t["centre"] + dir * 40.0
	await physics_frame
	guns.tick(1.5)
	guns.tick(0.30)
	if _health(enemy) != 5 or guns.arrows.is_empty() or guns.arrows[0].in_flight():
		printerr("FAIL tower_guns: stationary enemy did not take damage on impact")
		fail += 1
	else:
		if guns.arrows[0].position != enemy.global_position:
			printerr("FAIL tower_guns: impact missed the stationary enemy's position")
			fail += 1
	guns.tick(0.2)
	if _health(enemy) != 5 or not guns.arrows.is_empty():
		printerr("FAIL tower_guns: impact did not clear or damage repeated inside cooldown")
		fail += 1
	enemy.global_position = t["centre"] + dir * 100.0
	guns.tick(2.0)
	if _health(enemy) != 5:
		printerr("FAIL tower_guns: outside range health %s, want 5" % _health(enemy))
		fail += 1
	enemy.global_position = t["centre"] + dir * 64.0
	var wall: Vector2i = t["flag"] + Vector2i(dir) * 2
	t["world"].generate_chunk(t["world"].map_to_local(wall))
	var blocked: Array[Vector2i] = [wall]
	if not t["world"].place_wall_cells(blocked):
		printerr("FAIL tower_guns: could not place a wall at %s" % wall)
		fail += 1
	else:
		await physics_frame
		guns.tick(0.05)
		if not guns.arrows.is_empty():
			printerr("FAIL tower_guns: wall let a shot through")
			fail += 1
		t["world"]._walls.erase_cells(blocked)
		await physics_frame
		guns.tick(0.05)
		guns.tick(0.45)
		if _health(enemy) != 4:
			printerr(
				(
					"FAIL tower_guns: blocked ray spent the cooldown, health %s, want 4"
					% _health(enemy)
				)
			)
			fail += 1
	(enemy.get_node("Health") as PlayerHealth).set_health_now(6)
	t["world"]._structures.set_owner(t["id"], 0)
	guns.tick(2.0)
	if not guns.arrows.is_empty():
		printerr("FAIL tower_guns: neutral owner shot")
		fail += 1
	t["world"]._structures.set_owner(t["id"], StructurePlacer.OWNER_MOBS)
	guns.tick(0.05)
	if not guns.arrows.is_empty():
		printerr("FAIL tower_guns: mob owner shot")
		fail += 1
	t["scene"].queue_free()
	if fail == 0:
		print("PASS test_tower_guns")
	return fail


func _test_tower_ambient_kill_points() -> int:
	print("-- test_tower_ambient_kill_points")
	var t := _guns("tower_ambient_kill_points")
	if t.is_empty():
		return 1
	_body(t, 1, t["dir"] * 8.0)
	var mobs: MobSpawner = t["scene"].get_node("World/Mobs")
	var points: Points = t["scene"].get_node("Points")
	var guns: TowerGuns = t["guns"]
	var settings = root.get_node("GameSettings")
	var previous_damage: int = settings.tower_damage
	settings.tower_damage = 3
	var awards: Array[Vector2i] = []
	points.total_changed.connect(
		func(peer: int, _total: int, amount: int, reason: String) -> void:
			if reason == "mob_kill":
				awards.append(Vector2i(peer, amount))
	)
	var expected: Array[Vector2i] = []
	var worth := {"slime": 5, "crab": 8, "piglet": 10, "spitter": 8}
	var passed := true
	for wave in 2:
		mobs.run_ambient_tick()
		var roster := mobs.mobs()
		if roster.is_empty():
			passed = false
			break
		var mob: Mob = roster.pop_front()
		for other: Mob in roster:
			other.queue_free()
		mob.set_physics_process(false)
		mob.global_position = t["centre"] + t["dir"] * 48.0
		await physics_frame
		guns.tick(2.0)
		guns.tick(0.35)
		expected.append(Vector2i(1, worth[mob.mob_type]))
		passed = mob.state == Mob.State.DYING and passed
		mobs.clear_mobs()
	passed = passed and awards == expected
	settings.tower_damage = previous_damage
	t["scene"].queue_free()
	if not passed:
		printerr("FAIL tower_ambient_kill_points: awards %s, expected %s" % [awards, expected])
	return 0 if passed else 1
