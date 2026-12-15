extends "res://Scripts/mechanics/structures/ground_cast.gd"

const MINE_FOOT := [
	Vector2(9, 12),
	Vector2(24, 8),
	Vector2(32, 12),
	Vector2(31, 24),
	Vector2(32, 26),
	Vector2(24, 27),
	Vector2(13, 22),
	Vector2(12, 23),
]
const MILL_FOOT := [
	Vector2(13, 8),
	Vector2(24, 5),
	Vector2(36, 8),
	Vector2(42, 24),
	Vector2(38, 26),
	Vector2(24, 25),
	Vector2(9, 26),
	Vector2(9, 24),
]
const MINE_APPROACH := Rect2i(18, 23, 13, 13)
const MILL_APPROACH := Rect2i(15, 23, 17, 13)

var _base: Dictionary[Array, Shape] = {}
var _joins: Dictionary[Array, Shape] = {}


func _init(map: TileMap, mine_feet: Array, mill_feet: Array, size: Vector2i) -> void:
	super(map, true)
	name = "ProductionGroundCasts"
	for mine: bool in [true, false]:
		var feet := mine_feet if mine else mill_feet
		var foot := PackedVector2Array(MINE_FOOT if mine else MILL_FOOT)
		var approach := MINE_APPROACH if mine else MILL_APPROACH
		for turns in 4:
			var plot := layout(map, Vector2i.ZERO, mine, turns)
			var pose: Transform2D = plot["pose"]
			var shift: Vector2 = plot["art_shift"]
			var basis := Transform2D(pose.get_rotation(), Vector2.ZERO)
			var opening := _rotated_rect(basis, approach)
			_base[[mine, turns]] = define_shape(basis * foot, 5, [opening])
			for side in WallSolver.STEPS.size():
				var step := WallSolver.STEPS[side]
				for index in feet[side].size():
					var offset := join_cell(step, index, size)
					var center := Vector2(offset * 16) + Vector2(8, 8) - shift
					var footing: Vector2 = feet[side][index]
					var across := Vector2(step).orthogonal() * 3.0
					for reach: int in [4, 6]:
						var end := center + Vector2(step * (8 + reach))
						var polygon := PackedVector2Array(
							[footing - across, end - across, end + across, footing + across]
						)
						_joins[[mine, turns, side, index, reach]] = define_shape(
							basis * polygon, 5, [opening]
						)
	bake()


func place_production(id: int, plot: Dictionary, joins: Array) -> void:
	var mine: bool = plot["mine"]
	var turns: int = plot["turns"]
	var pieces: Array[Shape] = [_base[[mine, turns]]]
	var gates: Array[Vector2i] = []
	for join: Array in joins:
		if join[4]:
			gates.append(join[8])
		else:
			pieces.append(_joins[[mine, turns, join[5], join[6], join[7]]])
	place(id, plot["cast_origin"], pieces, gates)


static func layout(map: TileMap, top_left: Vector2i, mine: bool, turns: int) -> Dictionary:
	var pose := Transform2D(
		FootprintOrientation.angle_rad(turns), MineCart.footprint_position(map, top_left, turns)
	)
	pose.origin -= pose.basis_xform(MineCart.FOOTPRINT_CENTER)
	var art_shift := Vector2.ZERO
	if not mine:
		art_shift = pose.affine_inverse() * map.map_to_local(top_left + Vector2i.ONE)
		art_shift -= SawmillAnim.FOOTPRINT_CENTER
	return {
		"pose": pose,
		"art_shift": art_shift,
		"mine": mine,
		"turns": posmod(turns, 4),
		"cast_origin": Vector2i((pose * art_shift).round()),
	}


static func join_cell(step: Vector2i, index: int, size: Vector2i) -> Vector2i:
	if step.x != 0:
		return Vector2i(0 if step.x < 0 else size.x - 1, index)
	return Vector2i(index, 0 if step.y < 0 else size.y - 1)


static func _rotated_rect(basis: Transform2D, box: Rect2i) -> Rect2i:
	var first := (basis * Vector2(box.position)).round()
	var last := (basis * Vector2(box.end)).round()
	return Rect2i(Vector2i(first.min(last)), Vector2i((last - first).abs()))
