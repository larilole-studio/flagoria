## launch: --seed 22
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const HUD := "CanvasLayer1/"

var _map: TileMap
var _spitter: Spitter
var _shots: Node


func run() -> void:
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	var spawner := current_scene.get_node("World/Mobs") as MobSpawner
	_shots = spawner.get_node("Projectiles")
	await grant_resources()
	step("approach a spitter across open ground")
	if not await _reach_spitter(spawner):
		_fail("spitter: could not reach a wind-up across open ground")
		return
	await snapshot("spitter-wind-up")
	var health := hero().get_node("Health") as PlayerHealth
	if await _watch_hit(health) and await _use_cover(health):
		await _defeat_spitter()


func _watch_hit(health: PlayerHealth) -> bool:
	var before := health.health
	step("stand still and take a projectile hit")
	if not await wait_until(func() -> bool: return _flight() != null, 2.0):
		return _fail("spitter: no shot appeared")
	var shot := _flight()
	var from := shot.global_position
	var shot_name := shot.name
	if not await wait_until(
		func() -> bool:
			return (
				is_instance_valid(shot)
				and shot.is_inside_tree()
				and shot.name == shot_name
				and not shot.impacted
				and shot.global_position.distance_to(from) >= 12.0
			),
		1.0
	):
		return _fail("spitter: no clear view of the projectile in flight")
	await snapshot("spit-in-flight")
	if not await wait_until(func() -> bool: return health.health == before - 2, 4.5):
		return _fail("spitter: early projectile did not take one heart")
	await snapshot("spit-hit")
	return true


func _use_cover(health: PlayerHealth) -> bool:
	step("place a wall and watch it stop the next shot")
	var wall := await _build_cover()
	if wall == Vector2i.MAX:
		return _fail("spitter: no wall between the hero and the mob could be placed")
	# Shots aimed before construction can still be in flight.
	if not await wait_until(
		func() -> bool: return _flight() == null and not _wall_impact(wall), 2.0
	):
		return _fail("spitter: shots in flight did not clear")
	var hits: Array[int] = []
	var record_hit := func(amount: int) -> void: hits.append(amount)
	health.damaged.connect(record_hit)
	var struck_wall := await wait_until(func() -> bool: return _wall_impact(wall), 5.0)
	health.damaged.disconnect(record_hit)
	if not struck_wall:
		return _fail("spitter: no shot struck the wall")
	if not hits.is_empty():
		return _fail("spitter: shot through a wall damaged the hero")
	await snapshot("spit-blocked-by-wall")
	return true


func _defeat_spitter() -> void:
	step("throw a bomb over the wall")
	await tap_key(KEY_2)
	var at := to_window(_spitter, Vector2(0, -4))
	await _aim_at(at)
	if not await wait_until(
		func() -> bool: return not is_instance_valid(_spitter) or _spitter.state == Mob.State.DYING,
		5.0
	):
		_fail("spitter: bomb did not kill the mob")
		return
	await snapshot("spitter-defeated")
	done(true)


func _reach_spitter(spawner: MobSpawner) -> bool:
	for attempt in 4:
		var route := _approach(spawner)
		if route.is_empty():
			return false
		for cell in route:
			if _spitter.spit_winding:
				return true
			if not await WalkCells.walk(self, _map, hero(), cell):
				return false
		if await wait_until(func() -> bool: return _spitter.spit_winding, 1.5):
			return true
		print("spitter moved during approach: ", _cell_at(_spitter.global_position))
	return false


func _approach(spawner: MobSpawner) -> Array[Vector2i]:
	var feet := hero().get_node("CollisionShape2D") as CollisionShape2D
	var start := _cell_at(feet.global_position)
	var best: Array[Vector2i] = []
	for mob in spawner.mobs():
		if not mob is Spitter:
			continue
		var origin := _cell_at(mob.global_position)
		for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if not [1, 2, 3, 4].all(
				func(n: int) -> bool: return _map.predicted_clear(origin + dir * n)
			):
				continue
			var route := WalkCells.route(_map, start, origin + dir * 3, 1)
			if route.is_empty():
				continue
			if best.is_empty() or route.size() < best.size():
				best = route
				_spitter = mob
	if _spitter != null:
		print("spitter approach: hero at ", start, ", mob at ", _cell_at(_spitter.global_position))
	else:
		print("spitter approach: no reachable spitter from ", start)
	return best


func _cell_at(pos: Vector2) -> Vector2i:
	return _map.local_to_map(_map.to_local(pos))


func _flight() -> MobSpitProjectile:
	for child in _shots.get_children():
		var shot := child as MobSpitProjectile
		if shot != null and not shot.impacted:
			return shot
	return null


func _build_cover() -> Vector2i:
	var interaction := current_scene.get_node(INTERACTION) as Interaction
	var placer := ConstructionPlacer.new(_map)
	var ray := _shot_cells()
	await toggle_mode()
	for wall: Vector2i in ray.slice(1, -1):
		if not interaction.in_reach(wall):
			continue
		var why := placer.can_place_geometry(BuildCosts.WALL_BLOCK, [wall])
		if why == [ConstructionPlacer.NOT_ADJACENT]:
			if not await _place_support(interaction, placer, wall, ray):
				continue
		elif not why.is_empty():
			continue
		await click(HUD + "BuildingsButton")
		await _choose_building(BuildPlacement.Tool.WALL)
		var origin := to_window(_map, _map.map_to_local(interaction.build.cost_cell))
		var target := to_window(_map, _map.map_to_local(wall))
		await BuildDrag.drag_touch(self, origin, target)
		await click(HUD + "WallAction")
		if _map.has_wall(wall):
			await tap_key(KEY_1)
			return wall
		return Vector2i.MAX
	return Vector2i.MAX


func _shot_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var from := _spitter.to_global(Vector2(0, -6))
	var to := hero().to_global(AttackAim.ORIGIN)
	for i in 21:
		var cell := _cell_at(to.lerp(from, i / 20.0))
		if cell not in cells:
			cells.append(cell)
	return cells


func _place_support(
	interaction: Interaction, placer: ConstructionPlacer, wall: Vector2i, ray: Array[Vector2i]
) -> bool:
	for choice in [
		[BuildCosts.MINE, BuildPlacement.Tool.MINE],
		[BuildCosts.SAWMILL, BuildPlacement.Tool.SAWMILL],
		[BuildCosts.BARRACKS, BuildPlacement.Tool.BARRACKS],
	]:
		var kind: StringName = choice[0]
		for dx in range(-3, 4):
			for dy in range(-3, 4):
				var anchor := wall + Vector2i(dx, dy)
				if not interaction.in_reach(anchor):
					continue
				var footprint := placer.footprint_of(kind, anchor)
				if footprint.any(func(cell: Vector2i) -> bool: return cell in ray):
					continue
				if not footprint.any(
					func(cell: Vector2i) -> bool: return (cell - wall).length_squared() == 1
				):
					continue
				if not placer.can_place_geometry(kind, [anchor]).is_empty():
					continue
				await click(HUD + "BuildingsButton")
				await _choose_building(choice[1])
				var centre := root.get_visible_rect().get_center()
				var origin := _cell_at(interaction.to_world(centre))
				var start := root.get_final_transform() * (centre + Vector2(-60, -64))
				var offset := to_window(_map, _map.map_to_local(anchor))
				offset -= to_window(_map, _map.map_to_local(origin))
				await BuildDrag.drag_touch(self, start, start + offset)
				var placed: Dictionary = _map.structure_placement_at(anchor)
				return placed.get("name", "") == String(kind)
	return false


func _wall_impact(cell: Vector2i) -> bool:
	for child in _shots.get_children():
		var shot := child as MobSpitProjectile
		if shot != null and shot.impacted and _cell_at(shot.global_position + shot.heading) == cell:
			return true
	return false


func _aim_at(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
