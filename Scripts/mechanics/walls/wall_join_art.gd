class_name WallJoinArt
extends Node2D

const PIECES := preload("res://art/flagoria/wall_join_pieces.png")
const SIZE := Vector2(12, 12)
const DIAGONAL_NODE := "WallDiagonalJoins"

var _joins: Array[Array] = []


static func draw_join(item: Node2D, start: Vector2, end: Vector2, stone: bool) -> void:
	var span := end - start
	var axis := posmod(roundi(span.angle() / (PI / 4.0)), 4)
	var source := Rect2(Vector2(axis * SIZE.x, SIZE.y if stone else 0.0), SIZE)
	var count := maxi(1, ceili(maxf(absf(span.x), absf(span.y)) / 3.0))
	for i in count:
		var at := start.lerp(end, (i + 0.5) / count).round()
		item.draw_texture_rect_region(PIECES, Rect2(at - SIZE / 2.0, SIZE), source)


static func sync_diagonals(map: TileMap, walls: Dictionary, free_walls: Dictionary) -> void:
	var joins := _diagonal_spans(map, walls, free_walls)
	var art := map.get_node_or_null(DIAGONAL_NODE) as WallJoinArt
	if joins.is_empty():
		if art != null:
			map.remove_child(art)
			art.queue_free()
		return
	if art == null:
		art = WallJoinArt.new()
		art.name = DIAGONAL_NODE
		map.add_child(art)
	if joins != art._joins:
		art._joins = joins
		art.queue_redraw()


static func _diagonal_spans(
	map: TileMap, walls: Dictionary, free_walls: Dictionary
) -> Array[Array]:
	var joins: Array[Array] = []
	for cell: Vector2i in walls:
		var wall: Dictionary = walls[cell]
		if not _takes_diagonal_join(wall):
			continue
		for x in [-1, 1]:
			var other := cell + Vector2i(x, 1)
			var neighbor: Dictionary = walls.get(other, {})
			if not (free_walls.has(cell) or free_walls.has(other)):
				continue
			if not _takes_diagonal_join(neighbor):
				continue
			if walls.has(cell + Vector2i(x, 0)) or walls.has(cell + Vector2i.DOWN):
				continue
			joins.append(
				[
					map.map_to_local(cell) + Vector2(0, -2),
					map.map_to_local(other) + Vector2(0, -2),
					wall["family"] == WallSolver.STONE,
					neighbor["family"] == WallSolver.STONE
				]
			)
	return joins


static func _takes_diagonal_join(wall: Dictionary) -> bool:
	var family: String = wall.get("family", "")
	return (
		(family == WallSolver.PALISADE or family == WallSolver.STONE)
		and not wall.get("gate", false)
		and not wall.get("hide_collar", false)
	)


func _draw() -> void:
	for join in _joins:
		var start: Vector2 = join[0]
		var end: Vector2 = join[1]
		if join[2] == join[3]:
			draw_join(self, start, end, join[2])
		else:
			var middle := (start + end) / 2.0
			draw_join(self, start, middle, join[2])
			draw_join(self, middle, end, join[3])
