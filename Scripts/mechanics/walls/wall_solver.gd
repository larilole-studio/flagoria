class_name WallSolver
extends RefCounted
## Picks the wall piece for each wall cell from its neighbours (#36, #414).
## Stone (WALL_*), wooden palisade (PALISADE_*) and tower ring (TOWER_STONE_*)
## cells share one solver. Each cell keeps its own family. A palisade that
## touches stone gets collar caps instead of a baked join piece. Pure: no
## TileMap access.

const STONE := "WALL"
const PALISADE := "PALISADE"
const TOWER := "TOWER"

## Neighbour steps in mask bit order: N 1, E 2, S 4, W 8.
const STEPS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const SIDE := ["N", "E", "S", "W"]
const MASK_TABLE := {
	0: "POST",
	1: "END_S",
	2: "END_W",
	4: "END_N",
	8: "END_E",
	5: "V",
	10: "H",
	6: "CORNER_OUT_NW",
	12: "CORNER_OUT_NE",
	3: "CORNER_OUT_SW",
	9: "CORNER_OUT_SE",
	14: "T_N",
	13: "T_E",
	11: "T_S",
	7: "T_W",
	15: "CROSS",
}
## Corner quadrant -> the diagonal reached by stepping along both of its arms.
const BEND_STEP := {
	"NW": Vector2i(1, 1),
	"NE": Vector2i(-1, 1),
	"SW": Vector2i(1, -1),
	"SE": Vector2i(-1, -1),
}
## Offset inside the 3x3 tower -> ring name. The centre (1, 1) is the flag.
const RING_AT := {
	Vector2i(0, 0): "NW",
	Vector2i(1, 0): "N",
	Vector2i(2, 0): "NE",
	Vector2i(0, 1): "W",
	Vector2i(2, 1): "E",
	Vector2i(0, 2): "SW",
	Vector2i(1, 2): "S",
	Vector2i(2, 2): "SE",
}
## Outer sides of a ring cell, already in N, E, S, W order (SE is E then S).
const RING_ARMS := {
	"NW": "NW",
	"N": "N",
	"NE": "NE",
	"W": "W",
	"E": "E",
	"SW": "SW",
	"S": "S",
	"SE": "ES",
}


static func ring_at(offset: Vector2i) -> String:
	return RING_AT.get(offset, "")


static func solve(walls: Dictionary) -> Dictionary:
	## cell -> {"family", "gate", "open", "damage", "ring"}. Missing keys: closed
	## undamaged stone. Returns TileCatalog names. Every entry is a neighbour.
	## Gate N+S is GATE_V, else GATE_H. CORNER_OUT flips to CORNER_IN in a notch.
	## Damage applies to plain H and V only.
	var runs := _empty_runs(walls)
	var exterior := _exterior_runs(runs)
	var out := {}
	for cell: Vector2i in walls:
		var w: Dictionary = walls[cell]
		var family: String = w.get("family", STONE)
		var mask := neighbor_mask(walls, cell)
		if family == TOWER:
			out[cell] = _tower_piece(str(w.get("ring", "")), mask)
			continue
		var piece: String
		if w.get("gate", false):
			piece = "GATE_V" if mask & 5 == 5 else "GATE_H"
			if w.get("open", false) and TileCatalog.TILES.has("%s_%s_OPEN" % [family, piece]):
				piece += "_OPEN"
		else:
			piece = MASK_TABLE[mask]
			if piece.begins_with("CORNER_OUT_"):
				var q := piece.right(2)
				var step: Vector2i = BEND_STEP[q]
				if (
					_is_exterior(cell + step, runs, exterior)
					and not _is_exterior(cell - step, runs, exterior)
				):
					piece = "CORNER_IN_" + q
			var damage: String = w.get("damage", "")
			if (
				damage != ""
				and (piece == "H" or piece == "V")
				and TileCatalog.TILES.has("%s_%s_DMG_%s" % [family, piece, damage])
			):
				piece += "_DMG_" + damage
		out[cell] = family + "_" + piece
	return out


static func neighbor_mask(walls: Dictionary, cell: Vector2i) -> int:
	var mask := 0
	for i in STEPS.size():
		if walls.has(cell + STEPS[i]):
			mask |= 1 << i
	return mask


static func caps(walls: Dictionary) -> Dictionary:
	## Palisade cell -> CAP_COLLAR_* overlays in N, E, S, W order.
	## The elevated castle draws its own join to its recessed sprite.
	var out := {}
	for cell: Vector2i in walls:
		var w: Dictionary = walls[cell]
		if w.get("family", STONE) != PALISADE:
			continue
		var list: Array[String] = []
		for i in STEPS.size():
			var at: Vector2i = cell + STEPS[i]
			if walls.has(at) and _is_stone(walls[at]) and not walls[at].get("hide_collar", false):
				list.append("CAP_COLLAR_" + SIDE[i])
		if not list.is_empty():
			out[cell] = list
	return out


static func _is_stone(w: Dictionary) -> bool:
	var family: String = w.get("family", STONE)
	return family == STONE or family == TOWER


static func _tower_piece(ring: String, mask: int) -> String:
	var arms := ""
	var possible: String = RING_ARMS.get(ring, "")
	for i in possible.length():
		var bit := "NESW".find(possible[i])
		if bit >= 0 and (mask & (1 << bit)) != 0:
			arms += possible[i]
	return "TOWER_STONE_%s_%s" % [ring, "X" if arms.is_empty() else arms]


static func _empty_runs(walls: Dictionary) -> Dictionary[int, Array]:
	var rows: Dictionary[int, Array] = {}
	if walls.is_empty():
		return rows
	var first: Vector2i = walls.keys()[0]
	var left := first.x
	var right := first.x
	for cell: Vector2i in walls:
		left = mini(left, cell.x)
		right = maxi(right, cell.x)
		if not rows.has(cell.y):
			rows[cell.y] = []
		rows[cell.y].append(cell.x)
	for y: int in rows:
		var columns: Array = rows[y]
		columns.sort()
		var runs: Array[Vector2i] = []
		var start := left - 1
		for x: int in columns:
			if start < x:
				runs.append(Vector2i(start, x - 1))
			start = x + 1
		runs.append(Vector2i(start, right + 1))
		rows[y] = runs
	return rows


static func _exterior_runs(rows: Dictionary[int, Array]) -> Dictionary[Vector2i, bool]:
	## Non-wall cells reachable from the edge of the walls' bounding box grown
	## by one cell. Everything else in the box is enclosed.
	var exterior: Dictionary[Vector2i, bool] = {}
	var pending: Array[Vector3i] = []
	for y: int in rows:
		var runs: Array = rows[y]
		for index in runs.size():
			if index == 0 or index == runs.size() - 1 or not rows.has(y - 1) or not rows.has(y + 1):
				var run: Vector2i = runs[index]
				exterior[Vector2i(run.x, y)] = true
				pending.append(Vector3i(run.x, y, run.y))
	while not pending.is_empty():
		var run: Vector3i = pending.pop_back()
		for y: int in [run.y - 1, run.y + 1]:
			if not rows.has(y):
				continue
			var adjacent: Array = rows[y]
			var index := _run_at_or_after(adjacent, run.x)
			while index < adjacent.size() and adjacent[index].x <= run.z:
				var next: Vector2i = adjacent[index]
				var key := Vector2i(next.x, y)
				if not exterior.has(key):
					exterior[key] = true
					pending.append(Vector3i(next.x, y, next.y))
				index += 1
	return exterior


static func _is_exterior(
	cell: Vector2i, rows: Dictionary[int, Array], exterior: Dictionary[Vector2i, bool]
) -> bool:
	if not rows.has(cell.y):
		return true
	var runs: Array = rows[cell.y]
	var index := _run_at_or_after(runs, cell.x)
	if index == runs.size() or cell.x < runs[0].x:
		return true
	var run: Vector2i = runs[index]
	return cell.x >= run.x and exterior.has(Vector2i(run.x, cell.y))


static func _run_at_or_after(runs: Array, x: int) -> int:
	var low := 0
	var high := runs.size()
	while low < high:
		var middle := (low + high) >> 1
		if runs[middle].y < x:
			low = middle + 1
		else:
			high = middle
	return low
