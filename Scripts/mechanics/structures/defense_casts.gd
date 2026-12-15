extends "res://Scripts/mechanics/structures/ground_cast.gd"

const ELEVATION := 16.0
const LENGTH := 7
const FOOT := [
	Vector2(7, 53),
	Vector2(37, 49),
	Vector2(42, 52),
	Vector2(40, 55),
	Vector2(35, 58),
	Vector2(22, 60),
	Vector2(12, 61),
	Vector2(7, 58),
]
const DOOR_APPROACH := Rect2i(16, 57, 12, 12)

static var _placed_textures: Dictionary[Texture2D, Texture2D] = {}

var _base: Shape
var _join_shapes: Dictionary[Array, Shape] = {}


static func placed_texture(source: Texture2D) -> Texture2D:
	if not _placed_textures.has(source):
		var image := source.get_image()
		for y in image.get_height():
			for x in image.get_width():
				if image.get_pixel(x, y).to_rgba32() == 0x2a223838:
					image.set_pixel(x, y, Color.TRANSPARENT)
		_placed_textures[source] = ImageTexture.create_from_image(image)
	return _placed_textures[source]


func _init(map: TileMap) -> void:
	super(map, true)
	_base = define_shape(PackedVector2Array(FOOT), LENGTH, [DOOR_APPROACH])
	for offset: Vector2i in WallSolver.RING_AT:
		for side: String in WallSolver.RING_ARMS[WallSolver.RING_AT[offset]]:
			var step := WallSolver.STEPS["NESW".find(side)]
			for stone: bool in [false, true]:
				var footing := foundation_shape(offset, step, stone, false)
				var start := footing[0] + Vector2(0, ELEVATION)
				var end := footing[1] + Vector2(0, ELEVATION)
				var across := footing[2]
				var polygon := PackedVector2Array(
					[start - across, end - across, end + across, start + across]
				)
				_join_shapes[[offset, step, stone]] = define_shape(polygon, LENGTH, [DOOR_APPROACH])
	bake()


func place_defense(id: int, plot: Vector2i, origin: Vector2i, joins: Array) -> void:
	# Both defense types use the same upright sprite at every plot rotation.
	var pieces: Array[Shape] = [_base]
	var gates: Array[Vector2i] = []
	for join: Array in joins:
		if join[3]:
			gates.append(plot + join[0] + join[1])
		else:
			pieces.append(_join_shapes[[join[0], join[1], join[2]]])
	place(id, origin, pieces, gates)


static func foundation_shape(
	offset: Vector2i, step: Vector2i, stone: bool, gate: bool
) -> Array[Vector2]:
	var edge := Vector2(offset * 16) + Vector2(8, 8) + Vector2(step * 8)
	var footing := edge - Vector2(step * 8)
	var end := edge + Vector2(step * 2)
	if step.x != 0:
		footing.y = maxf(footing.y, 25.0)
	elif step.y < 0:
		footing.x = clampf(footing.x, 14.0, 34.0)
		footing.y = 27.0
	elif stone:
		end.y += 10.0
	if gate:
		end = edge + Vector2(step * 3)
	var width := 8.0 if stone and step.y > 0 else 4.0
	var across := Vector2(0, width) if step.x != 0 else Vector2(width, 0)
	return [footing, end, across]
