extends "res://Scripts/mechanics/structures/ground_cast.gd"
## Bakes wall feet once. Solves only select masks and clip their ground coverage.

const LENGTH := 4
const TILE_HALF := 8
const SPILL := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]
const HORIZONTAL_GATE := 16
const VERTICAL_GATE := 17
const HORIZONTAL := 10
const STRIP_MASKS := [HORIZONTAL, HORIZONTAL | 1, HORIZONTAL | 4, HORIZONTAL | 5]
const STRIP_WIDTHS := [4, 2]

static var _shared_texture: ImageTexture
static var _feet: Array[Shape] = []
static var _strips: Dictionary[Vector2i, Shape] = {}

var _states: Dictionary[Vector2i, Array] = {}


func _init(map: TileMap) -> void:
	super(map, true)
	name = "WallGroundCasts"
	if _shared_texture == null:
		_load_atlas()
		_shared_texture = _texture
	else:
		_texture = _shared_texture


func _load_atlas() -> void:
	for mask in 16:
		_feet.append(define_shape(_foot(mask), LENGTH, []))
	_feet.append(
		define_shape(_foot(HORIZONTAL), LENGTH, [Rect2i(-4, -TILE_HALF, 8, 2 * TILE_HALF + LENGTH)])
	)
	_feet.append(
		define_shape(_foot(5), LENGTH, [Rect2i(-TILE_HALF, -4, 2 * TILE_HALF + LENGTH, 8)])
	)
	for width: int in STRIP_WIDTHS:
		for mask: int in STRIP_MASKS:
			_strips[Vector2i(mask, width)] = define_shape(_foot(mask, width), LENGTH, [])
	bake()


func sync(walls: Dictionary, solved: Dictionary, outside: Dictionary, stone: Dictionary) -> void:
	var approaches := {}
	for cell: Vector2i in walls:
		if walls[cell].get("gate", false):
			var axis := (
				Vector2i.RIGHT if _gate_shape(solved[cell]) == VERTICAL_GATE else Vector2i.DOWN
			)
			approaches[cell + axis] = true
			approaches[cell - axis] = true

	var next: Dictionary[Vector2i, Array] = {}
	for cell: Vector2i in walls:
		if not _casts_wall(cell, walls, stone):
			continue
		var gate: bool = walls[cell].get("gate", false)
		var foot := _gate_shape(solved[cell]) if gate else WallSolver.neighbor_mask(walls, cell)
		var excluded: Array[Vector2i] = []
		for offset: Vector2i in SPILL:
			var target := cell + offset
			var neighbor: Dictionary = walls.get(target, {})
			# A gate's own jamb mask keeps the central strip clear. Its neighbours
			# cannot spill across that strip or the cells leading to it.
			if (
				neighbor.get("gate", false)
				or (not gate and approaches.has(target))
				or (neighbor.is_empty() and not outside.has(target))
			):
				excluded.append(target)
		next[cell] = [foot, excluded, 1]

	_merge_strips(next)
	for cell: Vector2i in _states:
		if not next.has(cell):
			erase(_id(cell))
	for cell: Vector2i in next:
		var state := next[cell]
		if _states.get(cell) == state:
			continue
		var foot: int = state[0]
		var width: int = state[2]
		var shape := _feet[foot] if width == 1 else _strips[Vector2i(foot, width)]
		place(_id(cell), Vector2i(_map.map_to_local(cell)), [shape], state[1])
	_states = next


static func _merge_strips(next: Dictionary[Vector2i, Array]) -> void:
	# Aligned strips keep edits local and use one atlas quad for repeated feet.
	for width: int in STRIP_WIDTHS:
		for cell: Vector2i in next.keys():
			if posmod(cell.x, width) != 0 or not next.has(cell):
				continue
			var state := next[cell]
			var foot: int = state[0]
			if foot not in STRIP_MASKS or not state[1].is_empty() or state[2] != 1:
				continue
			var matched := 1
			while matched < width and next.get(cell + Vector2i(matched, 0)) == state:
				matched += 1
			if matched == width:
				next[cell] = [foot, state[1], width]
				for offset in range(1, width):
					next.erase(cell + Vector2i(offset, 0))


func clear() -> void:
	for cell: Vector2i in _states:
		erase(_id(cell))
	_states.clear()


static func _casts_wall(cell: Vector2i, walls: Dictionary, stone: Dictionary) -> bool:
	var family: String = walls.get(cell, {}).get("family", "")
	return family in [WallSolver.PALISADE, WallSolver.STONE] or stone.has(cell)


static func _gate_shape(piece: String) -> int:
	return VERTICAL_GATE if piece.contains("_GATE_V") else HORIZONTAL_GATE


static func _id(cell: Vector2i) -> int:
	return (cell.x << 32) | (cell.y & 0xffffffff)


static func _foot(mask: int, width := 1) -> PackedVector2Array:
	var corners := PackedVector2Array(
		[Vector2(-5, -3), Vector2(5, -3), Vector2(5, 7), Vector2(-5, 7)]
	)
	var boundary := PackedVector2Array()
	for side in WallSolver.STEPS.size():
		var start := corners[side]
		var end := corners[(side + 1) % corners.size()]
		var step := Vector2(WallSolver.STEPS[side])
		var reach := TILE_HALF - start.dot(step)
		var segments := width if step.y != 0 else 1
		for index in segments:
			var column := index if side == 0 else width - index - 1
			if side == 3:
				column = 0
			var offset := Vector2(column * 2 * TILE_HALF, 0)
			boundary.append(start + offset)
			if mask & (1 << side):
				boundary.append(start + reach * step + offset)
				boundary.append(end + reach * step + offset)
				boundary.append(end + offset)
	return boundary
