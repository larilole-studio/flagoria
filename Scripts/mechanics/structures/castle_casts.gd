extends "res://Scripts/mechanics/structures/ground_cast.gd"

const PLINTH := [
	Vector2(14, 120),
	Vector2(19, 117),
	Vector2(92, 117),
	Vector2(99, 120),
	Vector2(99, 128),
	Vector2(14, 128),
]
const STAIR_APPROACH := Rect2i(43, 118, 27, 21)
const LENGTH := 9

var _plinth: Array[Shape] = []
var _joins: Dictionary[Array, Shape] = {}


func _init(map: TileMap, elevation: Vector2) -> void:
	super(map, true)
	name = "CastleGroundCasts"
	for turns in 4:
		var pose := Transform2D(FootprintOrientation.angle_rad(turns), Vector2.ZERO)
		var approach := _rotated_rect(pose, STAIR_APPROACH)
		_plinth.append(define_shape(pose * PackedVector2Array(PLINTH), LENGTH, [approach]))
		for column in 7:
			_define_join(turns, pose, Vector2(column * 16 + 8, 8), Vector2.UP, elevation, approach)
		_define_join(turns, pose, Vector2(8, 8), Vector2.LEFT, elevation, approach)
		for row in 5:
			_define_join(
				turns, pose, Vector2(104, row * 16 + 8), Vector2.RIGHT, elevation, approach
			)
	bake()


func place_castle(id: int, origin: Vector2i, turns: int, joins: Array) -> void:
	turns = posmod(turns, 4)
	var pieces: Array[Shape] = [_plinth[turns]]
	for join: Array in joins:
		pieces.append(_joins[[turns, join[0], join[1]]])
	place(id, origin, pieces)


func _define_join(
	turns: int,
	pose: Transform2D,
	center: Vector2,
	step: Vector2,
	elevation: Vector2,
	approach: Rect2i
) -> void:
	var from := center + elevation
	var to := from + step * 10.0
	var across := step.orthogonal() * 5.0
	var foot := PackedVector2Array([from - across, to - across, to + across, from + across])
	_joins[[turns, center, step]] = define_shape(pose * foot, LENGTH, [approach])


static func _rotated_rect(pose: Transform2D, rect: Rect2i) -> Rect2i:
	var first := (pose * Vector2(rect.position)).round()
	var last := (pose * Vector2(rect.end)).round()
	return Rect2i(Vector2i(first.min(last)), Vector2i((last - first).abs()))


func _draw() -> void:
	_draw_indexed()
