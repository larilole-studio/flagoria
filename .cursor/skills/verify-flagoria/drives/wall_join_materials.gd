## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const DIRECTIONS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i(1, -1),
	Vector2i.RIGHT,
	Vector2i.ONE,
	Vector2i.DOWN,
	Vector2i(-1, 1),
	Vector2i.LEFT,
	Vector2i(-1, -1)
]


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var center := map.local_to_map(map.to_local(hero().global_position))
	var camera := Camera2D.new()
	camera.zoom = Vector2(1.7, 1.7)
	current_scene.add_child(camera)
	current_scene.get_node("CanvasLayer1").hide()
	current_scene.get_node("World/Traders").hide()
	hero().hide()
	camera.make_current()

	step("wood and stone wall pairs in eight directions")
	var pairs: Array = []
	for i in DIRECTIONS.size():
		var at := center + Vector2i(i % 4 * 3 - 5, i / 4 * 4 + 2)
		pairs.append(_wall(at, false))
		pairs.append(_wall(at + DIRECTIONS[i], true))
	map.replace_wall_cells_from_host(pairs)
	camera.global_position = map.to_global(map.map_to_local(center + Vector2i(0, 4)))
	await process_frame
	await snapshot("wall-pairs")
	var has_diagonals := map.has_node("WallDiagonalJoins")
	map.replace_wall_cells_from_host([])
	var cleared := not map.has_node("WallDiagonalJoins")

	for kind in [DefenseStats.WOOD, "castle", "mine", "sawmill"]:
		if not await _building(map, camera, center, kind):
			done(false)
			return
	if not has_diagonals or not cleared:
		printerr(
			"wall_join_materials: diagonal art must appear for corner contacts and clear on removal"
		)
	done(has_diagonals and cleared)


func _building(map: TileMap, camera: Camera2D, anchor: Vector2i, kind: String) -> bool:
	step("%s wall contacts in eight directions" % kind)
	if map.replace_structures([[kind, 1, anchor]]) != 1:
		printerr("wall_join_materials: could not place %s" % kind)
		return false
	var cells := StructurePlacer.footprint(StructurePlacer.load_named(kind), anchor)
	var lo := anchor
	var hi := anchor
	for cell: Vector2i in cells:
		lo = lo.min(cell)
		hi = hi.max(cell)
	var center := (lo + hi) / 2
	# On a two-cell side, a cardinal wall already bridges an adjacent corner.
	var groups := [[0, 2, 4, 6], [1, 3, 5, 7]] if hi.y - lo.y == 1 else [range(8)]
	for group: Array in groups:
		for swap in [false, true]:
			var rows: Array = []
			for i: int in group:
				var dir := DIRECTIONS[i]
				var edge := Vector2i(
					lo.x if dir.x < 0 else (hi.x if dir.x > 0 else center.x),
					lo.y if dir.y < 0 else (hi.y if dir.y > 0 else center.y)
				)
				var stone: bool = ((i >> 1) % 2 == 0) != swap
				rows.append(_wall(edge + dir, stone))
			map.replace_wall_cells_from_host(rows)
			var label := "%s-%d-%s" % [kind, group[0], "b" if swap else "a"]
			await _capture(map, camera, center + Vector2i.UP, label)
	map.replace_wall_cells_from_host([])
	return true


func _wall(cell: Vector2i, stone: bool) -> Array:
	var level := WallProgression.STONE_LEVEL if stone else 1
	return [cell, 1, false, WallProgression.max_hp(level), level]


func _capture(map: TileMap, camera: Camera2D, cell: Vector2i, label: String) -> void:
	camera.global_position = map.to_global(map.map_to_local(cell))
	await process_frame
	await snapshot(label)
