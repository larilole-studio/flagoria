extends RefCounted
## Drive helpers for walking through tile cells using movement input.

const DIRECTIONS := [["ui_left", "ui_right"], ["ui_up", "ui_down"]]
const STALL_TICKS := 24
const MAX_TICKS := 150


static func cell_at(map: TileMap, hero: CharacterBody2D) -> Vector2i:
	var feet := hero.get_node("CollisionShape2D") as CollisionShape2D
	return map.local_to_map(map.to_local(feet.global_position))


static func follow(tree: SceneTree, map: TileMap, hero: CharacterBody2D, cell: Vector2i) -> bool:
	var feet := hero.get_node("CollisionShape2D") as Node2D
	var start := map.local_to_map(map.to_local(feet.global_position))
	var path := route(map, start, cell, int(str(hero.name)))
	if path.is_empty():
		return false
	var i := 1
	while i < path.size():
		var direction := path[i] - path[i - 1]
		var last := i
		while last + 1 < path.size() and last - i < 8 and path[last + 1] - path[last] == direction:
			last += 1
		if not await walk(tree, map, hero, path[last]):
			return false
		i = last + 1
	return true


static func walk(tree: SceneTree, map: TileMap, hero: CharacterBody2D, cell: Vector2i) -> bool:
	var feet := hero.get_node("CollisionShape2D") as CollisionShape2D
	var target := map.to_global(map.map_to_local(cell))
	var best_distance := feet.global_position.distance_to(target)
	var idle_ticks := 0
	var settling := cell_at(map, hero) == cell
	var collision := "none"
	_set_input(Vector2.ZERO)
	var waypoint_tolerance := Vector2(map.tile_set.tile_size) / 4.0
	for _tick in range(MAX_TICKS):
		var here := feet.global_position
		var distance := here.distance_to(target)
		if distance < best_distance - 0.25:
			best_distance = distance
			idle_ticks = 0
		else:
			idle_ticks += 1
		if hero.get_slide_collision_count() > 0:
			var hit := hero.get_slide_collision(0)
			collision = (
				"%s at %s (normal %s)" % [hit.get_collider(), hit.get_position(), hit.get_normal()]
			)

		var in_cell := cell_at(map, hero) == cell
		if settling and hero.velocity.is_zero_approx():
			if in_cell:
				return true
			settling = false
			idle_ticks = 0
		var coast: Vector2 = hero.velocity * (hero.velocity.length() / (2.0 * hero.FRICTION))
		var offset := target - here - coast
		if (
			in_cell
			and (
				(absf(offset.x) <= waypoint_tolerance.x and absf(offset.y) <= waypoint_tolerance.y)
				or idle_ticks >= STALL_TICKS
			)
		):
			settling = true
		_set_input(Vector2.ZERO if settling else offset)
		if idle_ticks >= STALL_TICKS and not settling:
			break
		await tree.physics_frame

	_set_input(Vector2.ZERO)
	printerr(
		"walk_cells: stalled requesting cell ",
		cell,
		", feet at ",
		feet.global_position,
		", last velocity ",
		hero.velocity,
		", last blocking collision ",
		collision
	)
	return false


static func _set_input(offset: Vector2) -> void:
	for axis in [0, 1]:
		Input.action_release(DIRECTIONS[axis][0])
		Input.action_release(DIRECTIONS[axis][1])
		if absf(offset[axis]) > 1.0:
			Input.action_press(DIRECTIONS[axis][int(offset[axis] > 0.0)])


static func route(
	map: TileMap, start: Vector2i, finish: Vector2i, owner: int, occupied: Array[Vector2i] = []
) -> Array[Vector2i]:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(start, Vector2i.ONE).expand(finish).grow(8)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in range(grid.region.position.y, grid.region.end.y):
		for x in range(grid.region.position.x, grid.region.end.x):
			var cell := Vector2i(x, y)
			if (
				not map.predicted_clear(cell)
				and not map.is_hero_exit(cell, owner)
				and map.predict_cell(cell)[1] != TileCatalog.WALL_GATE_H_OPEN
			):
				grid.set_point_solid(cell)
	for cell in occupied:
		if grid.region.has_point(cell):
			grid.set_point_solid(cell)
	grid.set_point_solid(start, false)
	return grid.get_id_path(start, finish)
