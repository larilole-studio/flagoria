class_name WallJoinArt
extends RefCounted

const PIECES := preload("res://art/flagoria/wall_join_pieces.png")
const SIZE := Vector2(12, 12)


static func draw_join(item: Node2D, start: Vector2, end: Vector2, stone: bool) -> void:
	var span := end - start
	var axis := posmod(roundi(span.angle() / (PI / 4.0)), 4)
	var source := Rect2(Vector2(axis * SIZE.x, SIZE.y if stone else 0.0), SIZE)
	var count := maxi(1, ceili(maxf(absf(span.x), absf(span.y)) / 3.0))
	for i in count:
		var at := start.lerp(end, (i + 0.5) / count).round()
		item.draw_texture_rect_region(PIECES, Rect2(at - SIZE / 2.0, SIZE), source)
