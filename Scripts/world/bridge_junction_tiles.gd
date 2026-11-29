class_name BridgeJunctionTiles
extends RefCounted
## Orthogonal bridge exits in N=1, E=2, S=4, W=8 order.
## The T suffix names the missing side. Atlas cells follow this fixed order.

const MASKS := [3, 9, 6, 12, 14, 13, 11, 7, 15]
const PIECES := [
	"CORNER_NE", "CORNER_NW", "CORNER_SE", "CORNER_SW", "T_N", "T_E", "T_S", "T_W", "CROSS"
]
const CELLS := [
	Vector2i(24, 9),
	Vector2i(25, 9),
	Vector2i(26, 9),
	Vector2i(27, 9),
	Vector2i(24, 10),
	Vector2i(25, 10),
	Vector2i(26, 10),
	Vector2i(27, 10),
	Vector2i(3, 8),
]
const PREFIX := "BRIDGE_PLANK_"


static func with_pieces(core: Dictionary, source_id: int) -> Dictionary:
	var entries := core.duplicate()
	for i in PIECES.size():
		var name: String = PREFIX + PIECES[i]
		entries[name] = {"source_id": source_id, "atlas": CELLS[i]}
		entries[name + "_WATER"] = {"source_id": source_id, "atlas": CELLS[i] + Vector2i(0, 2)}
	return entries


static func water_piece(mask: int) -> String:
	var idx := MASKS.find(mask)
	return "" if idx < 0 else PREFIX + PIECES[idx] + "_WATER"
