extends RefCounted
## Drive helpers for walking between tile centers through movement input.

const DIRECTIONS := [["ui_left", "ui_right"], ["ui_up", "ui_down"]]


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
	for axis in [0, 1]:
		for _frame in range(150):
			var offset: float = target[axis] - feet.global_position[axis]
			var speed: float = hero.velocity[axis]
			if absf(offset) < 1.5 and absf(speed) < 2.0:
				break
			var coast: float = speed * speed / (2.0 * hero.FRICTION)
			var move := absf(offset) > maxf(0.7, coast) or offset * speed < 0.0
			Input.action_release(DIRECTIONS[axis][0])
			Input.action_release(DIRECTIONS[axis][1])
			if move:
				Input.action_press(DIRECTIONS[axis][int(offset > 0.0)])
			await tree.physics_frame
		Input.action_release(DIRECTIONS[axis][0])
		Input.action_release(DIRECTIONS[axis][1])
		if absf(target[axis] - feet.global_position[axis]) >= 2.0:
			printerr("walk_cells: feet at ", feet.global_position, " want ", target)
			return false
	return true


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
