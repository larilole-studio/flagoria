## fixture
extends "res://.cursor/skills/verify-flagoria/drives/dedicated_play/play_common.gd"
## launch: --seed 49

const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")

var _role := OS.get_environment("FLAGORIA_COMBAT_ROLE")
var _port := int(OS.get_environment("FLAGORIA_COMBAT_PORT"))
var _fighter: Node2D
var _target: Mob
var _map: TileMap


func host_from_menu() -> void:
	var params: MapGenParams = root.get_node("MapGen").params
	params.set_island_size(MapGenParams.MEDIUM)
	await super.host_from_menu()


func run() -> void:
	if _role != "" and _port <= 0:
		_fail("set FLAGORIA_COMBAT_PORT for the paired drive")
		return
	var ready := (
		await _join_from_menu(_port)
		if _role == "client"
		else await start_game(_port if _role == "observer" else -1)
	)
	if not ready:
		return
	_map = current_scene.get_node(WORLD_MAP)
	if _role == "observer":
		await observe()
		return
	_fighter = hero()
	done(await fight())


func fight() -> bool:
	step("approach a living mob and aim a sword swing")
	if not await reach_mob():
		return _fail("no reachable mob in the seeded encounter")
	var before := _target.hp
	var health := _fighter.get_node("Health") as PlayerHealth
	await snapshot("before-sword")
	if not await swing_at_target():
		return _fail("touch drag did not start aiming")
	var struck := func() -> bool: return is_instance_valid(_target) and _target.hp == before - 1
	if not await wait_until(struck, 1.0):
		return _fail("the aimed sword did not deal one point of damage")
	await snapshot("sword-hit")

	step("stay in contact with the mob until death")
	var inventory_before: Dictionary = snapshot_state()["inventory"]
	if not await move_into_contact(health):
		return _fail("could not stay in contact with the mob")
	await process_frame
	await snapshot("zero-health")
	step("watch the fighter respawn at their home castle")
	if not await wait_until(func() -> bool: return health.respawn_count == 1, 5.0):
		return _fail("fighter did not respawn")
	if not await wait_until(
		func() -> bool: return _map.is_drawn(_map.local_to_map(_fighter.position)), 5.0
	):
		return _fail("the fighter's respawn ground did not draw")
	await snapshot("respawn")
	return health.health == 6 and snapshot_state()["inventory"] == inventory_before


func observe() -> void:
	step("wait for the joined fighter")
	var joined := func() -> bool:
		for id in players():
			if id != "1":
				_fighter = current_scene.get_node("World/" + id)
				return true
		return false
	if not await wait_until(joined, 30.0):
		_fail("no client joined")
		return
	await snapshot("client-joined")
	step("observe the client's sword hit")
	var saw_hit := func() -> bool:
		for mob: Mob in current_scene.get_node("World/Mobs").mobs():
			if (
				_fighter.isAttacking
				and mob.state == Mob.State.HURT
				and mob.position.distance_to(_fighter.position) < 40.0
			):
				_target = mob
				return true
		return false
	if not await wait_until(saw_hit, 35.0):
		_fail("the host did not see the client swing and the mob hurt")
		return
	await snapshot("sword-hit")
	var health := _fighter.get_node("Health") as PlayerHealth
	step("observe client death and respawn")
	if not await wait_until(health.is_dead, 18.0):
		_fail("the host did not see the client die")
		return
	await process_frame
	await snapshot("zero-health")
	if not await wait_until(func() -> bool: return health.respawn_count == 1, 5.0):
		_fail("the host did not see the client respawn")
		return
	await snapshot("respawn")
	done(health.health == 6)


func reach_mob() -> bool:
	if not await wait_until(func() -> bool: return not mobs_by_distance().is_empty(), 8.0):
		return false
	var owner := get_multiplayer().get_unique_id()
	var start := _map.local_to_map(_fighter.position)
	for mob: Mob in mobs_by_distance():
		if not is_instance_valid(mob) or mob.hp < 2:
			continue
		var goal := _map.local_to_map(mob.position)
		var route := Walk.route(_map, start, goal, owner)
		if route.is_empty() or route.size() > 28:
			continue
		for cell in route.slice(1):
			if not living(mob):
				break
			if sword_distance(mob):
				_target = mob
				return true
			if not await Walk.walk(self, _map, _fighter, cell):
				break
		if living(mob) and sword_distance(mob):
			_target = mob
			return true
		start = _map.local_to_map(_fighter.position)
	return false


func living(mob: Mob) -> bool:
	return is_instance_valid(mob) and mob.hp > 1


func sword_distance(mob: Mob) -> bool:
	return _fighter.position.distance_to(mob.position) <= 23.0


func swing_at_target() -> bool:
	var aim := _fighter.get_node("AttackAim") as AttackAim
	var center: Vector2 = root.get_final_transform() * aim.attack_button().aim_center()
	var direction := (
		(_target.hurt_box.global_position - aim.to_global(AttackAim.ORIGIN)).normalized()
	)
	var point := center + direction * 65.0
	touch(center, true)
	await process_frame
	var drag := InputEventScreenDrag.new()
	drag.position = point
	Input.parse_input_event(drag)
	await process_frame
	var aimed := aim.aiming
	if aimed:
		await snapshot("sword-aim")
	touch(point, false)
	return aimed


func touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	Input.parse_input_event(event)


func move_into_contact(health: PlayerHealth) -> bool:
	var deadline := Time.get_ticks_msec() + 16000
	while not health.is_dead() and Time.get_ticks_msec() < deadline:
		if not is_instance_valid(_target) or _target.hp <= 0:
			return false
		if _target.contact_box().intersects(Mob.player_box(_fighter)):
			await physics_frame
			continue
		var delta := _target.position - _fighter.position
		var axis := 0 if absf(delta.x) > absf(delta.y) else 1
		await hold(Walk.DIRECTIONS[axis][int(delta[axis] > 0.0)], 2)
	return health.is_dead()


func snapshot_state() -> Dictionary:
	var state := super.snapshot_state()
	if is_instance_valid(_fighter):
		var health := _fighter.get_node("Health") as PlayerHealth
		state["fighter"] = {
			"id": str(_fighter.name),
			"health": health.health,
			"respawns": health.respawn_count,
			"position": [_fighter.position.x, _fighter.position.y],
			"facing": _fighter.lastAnimDirection,
			"swing_turn": _fighter.swing_turn,
		}
		for entry: Dictionary in _map.placed_structures().values():
			if StartCastle.belongs_to(entry, int(str(_fighter.name))):
				var gate := _map.map_to_local(entry.anchor + StartCastle.GATE_FRONT)
				state["fighter"]["home_gate"] = [gate.x, gate.y]
				break
	if is_instance_valid(_target):
		state["mob"] = {"id": str(_target.name), "hp": _target.hp, "state": _target.state}
	return state
