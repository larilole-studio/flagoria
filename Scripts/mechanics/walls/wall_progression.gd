class_name WallProgression
extends RefCounted

enum RunChange { INVALID, PAINT, RESOLVE }

const BASE_HP := 14
const STONE_LEVEL := 6
const FORTRESS_LEVEL := 11
const MAX_LEVEL := 15

const _TILES := {
	"WALL_BANDED_POST": Vector2i(0, 11),
	"WALL_BANDED_END_N": Vector2i(1, 11),
	"WALL_BANDED_END_E": Vector2i(2, 11),
	"WALL_BANDED_END_S": Vector2i(3, 11),
	"WALL_BANDED_END_W": Vector2i(0, 12),
	"WALL_BANDED_CORNER_OUT_NW": Vector2i(1, 12),
	"WALL_BANDED_CORNER_OUT_NE": Vector2i(2, 12),
	"WALL_BANDED_CORNER_OUT_SW": Vector2i(3, 12),
	"WALL_BANDED_CORNER_OUT_SE": Vector2i(0, 13),
	"WALL_BANDED_CORNER_IN_NW": Vector2i(1, 13),
	"WALL_BANDED_CORNER_IN_NE": Vector2i(2, 13),
	"WALL_BANDED_CORNER_IN_SW": Vector2i(3, 13),
	"WALL_BANDED_CORNER_IN_SE": Vector2i(23, 13),
	"WALL_BANDED_GATE_H": Vector2i(24, 13),
	"WALL_BANDED_GATE_H_OPEN": Vector2i(25, 13),
	"WALL_BANDED_GATE_V": Vector2i(26, 13),
	"WALL_FORTRESS_POST": Vector2i(9, 6),
	"WALL_FORTRESS_END_N": Vector2i(10, 6),
	"WALL_FORTRESS_END_E": Vector2i(11, 6),
	"WALL_FORTRESS_END_S": Vector2i(12, 6),
	"WALL_FORTRESS_END_W": Vector2i(13, 6),
	"WALL_FORTRESS_H": Vector2i(14, 6),
	"WALL_FORTRESS_V": Vector2i(15, 6),
	"WALL_FORTRESS_CORNER_OUT_NW": Vector2i(16, 6),
	"WALL_FORTRESS_CORNER_OUT_NE": Vector2i(17, 6),
	"WALL_FORTRESS_CORNER_OUT_SW": Vector2i(18, 6),
	"WALL_FORTRESS_CORNER_OUT_SE": Vector2i(19, 6),
	"WALL_FORTRESS_CORNER_IN_NW": Vector2i(20, 6),
	"WALL_FORTRESS_CORNER_IN_NE": Vector2i(21, 6),
	"WALL_FORTRESS_CORNER_IN_SW": Vector2i(22, 6),
	"WALL_FORTRESS_CORNER_IN_SE": Vector2i(23, 6),
	"WALL_FORTRESS_T_N": Vector2i(24, 6),
	"WALL_FORTRESS_T_E": Vector2i(25, 6),
	"WALL_FORTRESS_T_S": Vector2i(26, 6),
	"WALL_FORTRESS_T_W": Vector2i(27, 6),
	"WALL_FORTRESS_CROSS": Vector2i(15, 7),
	"WALL_FORTRESS_GATE_H": Vector2i(16, 7),
	"WALL_FORTRESS_GATE_H_OPEN": Vector2i(17, 7),
	"WALL_FORTRESS_GATE_V": Vector2i(18, 7),
	"WALL_FORTRESS_H_DMG_CRACK": Vector2i(19, 7),
	"WALL_FORTRESS_H_DMG_CHUNK": Vector2i(20, 7),
	"WALL_FORTRESS_V_DMG_CRACK": Vector2i(21, 7),
}

static var _banded: Dictionary[Vector2i, Vector2i] = {}
static var _fortress: Dictionary[Vector2i, Vector2i] = {}


static func max_hp(level: int) -> int:
	return BASE_HP + roundi((level - 1) * 2.8)


static func snapshot_level(row: Array) -> int:
	if row.size() < 5:
		return 1
	if row[4] is int:
		return clampi(row[4], 1, MAX_LEVEL)
	return STONE_LEVEL if row[4] == true else 1


static func with_tiles(tiles: Dictionary, source_id: int) -> Dictionary:
	for name: String in _TILES:
		var banded := name.begins_with("WALL_BANDED_")
		var base := "WALL_" + name.trim_prefix("WALL_BANDED_" if banded else "WALL_FORTRESS_")
		var variants := _banded if banded else _fortress
		var atlas: Vector2i = _TILES[name]
		variants[tiles[base]["atlas"]] = atlas
		tiles[name] = {"source_id": source_id, "atlas": atlas}
	return tiles


static func display_atlas(base: Vector2i, level: int) -> Vector2i:
	if level >= FORTRESS_LEVEL:
		return _fortress.get(base, base)
	if level >= STONE_LEVEL:
		return _banded.get(base, base)
	return base


static func upgrade_run(walls: Dictionary, health: Dictionary, cells: Array[Vector2i]) -> RunChange:
	if cells.is_empty():
		return RunChange.INVALID
	for cell in cells:
		if not walls.has(cell) or walls[cell]["level"] >= MAX_LEVEL:
			return RunChange.INVALID
	var change := RunChange.PAINT
	for cell in cells:
		var wall: Dictionary = walls[cell]
		var level: int = wall["level"]
		health[cell] = health.get(cell, max_hp(level)) + max_hp(level + 1) - max_hp(level)
		wall["level"] = level + 1
		if wall["level"] == STONE_LEVEL:
			wall["family"] = WallSolver.STONE
			change = RunChange.RESOLVE
	return change
