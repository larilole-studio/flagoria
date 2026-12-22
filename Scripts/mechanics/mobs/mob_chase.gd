class_name MobChase
extends RefCounted
## Host movement for chasing mobs and bounded routes shared with soldiers.

const DETOUR_CELLS := 6
const DETOUR_RETRY := 0.5
const CARDINAL_STEPS := [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT]


static func step(mob: Mob, delta: float) -> void:
	if (
		not is_instance_valid(mob.target)
		or not Mob.is_alive(mob.target)
		or mob.position.distance_to(mob.target.position) > Mob.GIVE_UP_RADIUS
		or mob.position.distance_to(mob.home) > Mob.CHASE_LEASH
	):
		mob.target = null
		mob._calm = Mob.CALM_TIME
		mob._start_idle()
		return
	var to := mob.target.position - mob.position
	if to.length() < 1.0:
		return
	var travel := float(MobCatalog.stat(mob.mob_type, "chase_speed")) * delta
	var motion := to.limit_length(travel)
	if mob._chase_detour.is_empty() and not mob.step(motion, false):
		if mob._chase_detour_wait <= 0.0 and mob._world != null:
			mob._chase_detour_wait = DETOUR_RETRY
			mob._chase_detour = detour_to(mob, mob.target.global_position, DETOUR_CELLS)
		if mob._chase_detour.is_empty():
			if not mob.step(Vector2(motion.x, 0), false):
				mob.step(Vector2(0, motion.y), false)
	elif mob._chase_detour.is_empty():
		mob.facing = MobCatalog.facing_for(motion)
		return
	if not mob._chase_detour.is_empty():
		var offset := mob._chase_detour[0] - mob.global_position
		motion = offset.limit_length(travel)
		if offset.length() <= 0.01 or mob.step(motion, false):
			if offset.length() <= travel:
				mob._chase_detour.pop_front()
		else:
			mob._chase_detour.clear()
	mob.facing = MobCatalog.facing_for(motion)


static func detour_to(mob: Mob, goal: Vector2, radius: int) -> Array[Vector2]:
	# Try a bounded grid around the blocked position. Each waypoint uses
	# the same feet clearance and the same movement step as a direct walk.
	var world := mob._world
	var start := world.local_to_map(world.to_local(mob.global_position))
	var target := world.local_to_map(world.to_local(goal))
	var frontier: Array[Vector2i] = [start]
	var came_from: Dictionary[Vector2i, Vector2i] = {start: start}
	var closest := start
	var best := mob.global_position.distance_squared_to(goal)
	var cursor := 0
	while cursor < frontier.size():
		var cell := frontier[cursor]
		cursor += 1
		var distance := _cell_point(world, cell).distance_squared_to(goal)
		if distance < best:
			closest = cell
			best = distance
		if cell == target:
			break
		for step_dir: Vector2i in CARDINAL_STEPS:
			var next := cell + step_dir
			var offset := (next - start).abs()
			if maxi(offset.x, offset.y) > radius or came_from.has(next):
				continue
			if mob.can_stand_at(_cell_point(world, next)):
				came_from[next] = cell
				frontier.append(next)
	var route: Array[Vector2] = []
	if closest == start:
		return route
	while closest != start:
		route.append(_cell_point(world, closest))
		closest = came_from[closest]
	route.append(_cell_point(world, start))
	route.reverse()
	return route


static func _cell_point(world: TileMap, cell: Vector2i) -> Vector2:
	return world.to_global(world.map_to_local(cell))
