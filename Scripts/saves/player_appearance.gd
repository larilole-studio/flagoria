class_name PlayerAppearance
extends RefCounted

const COLORS := ["blue", "red", "gold", "violet", "teal", "rose", "ivory", "orange"]
const EMBLEMS := ["none", "diamond", "cross", "crown", "chevron"]
const GRID_SIZE := 7
const CUSTOM_PREFIX := "custom:"
const PIXEL_COUNT := GRID_SIZE * GRID_SIZE
const RAMP := {
	"blue": [Color("#26439a"), Color("#3b6fe0"), Color("#8ab2ff")],
	"red": [Color("#992e3e"), Color("#e04a4a"), Color("#ff9590")],
	"gold": [Color("#8d5f16"), Color("#e7b734"), Color("#ffe392")],
	"violet": [Color("#523882"), Color("#956bdd"), Color("#cdb1ff")],
	"teal": [Color("#125655"), Color("#20a59d"), Color("#86ede1")],
	"rose": [Color("#883065"), Color("#d6539e"), Color("#ffa9d7")],
	"ivory": [Color("#666979"), Color("#c2c7d4"), Color("#fbf8e9")],
	"orange": [Color("#983e1a"), Color("#ea7734"), Color("#ffb281")],
}
const PRESET_MASKS := {
	"none": 0,
	"diamond": 0x020e3efef8e08,
	"cross": 0x020408fe20408,
	"crown": 0x001f3effae4c9,
	"chevron": 0x000041c6d8e08,
}


class Badge:
	extends Control
	var cloth := Color.WHITE
	var ink := Color.BLACK
	var mask := 0

	func show_appearance(appearance: Dictionary) -> void:
		cloth = PlayerAppearance.cloth(appearance["color"])[1]
		ink = (
			Color("#252031") if cloth.srgb_to_linear().get_luminance() > 0.30 else Color("#fff5db")
		)
		mask = PlayerAppearance.emblem_mask(appearance["emblem"])
		queue_redraw()

	func _draw() -> void:
		var pixel := floorf(minf(size.x, size.y) / (PlayerAppearance.GRID_SIZE + 2))
		var extent := Vector2.ONE * pixel * (PlayerAppearance.GRID_SIZE + 2)
		var at := ((size - extent) / 2.0).floor()
		draw_rect(Rect2(at, extent), cloth.darkened(0.35))
		draw_rect(Rect2(at + Vector2.ONE * pixel, extent - Vector2.ONE * pixel * 2.0), cloth)
		for y in PlayerAppearance.GRID_SIZE:
			for x in PlayerAppearance.GRID_SIZE:
				if mask & (1 << (y * PlayerAppearance.GRID_SIZE + x)):
					var point := at + Vector2(x + 1, y + 1) * pixel
					draw_rect(Rect2(point, Vector2.ONE * pixel), ink)


static func validated(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var color: Variant = value.get("color")
	var emblem: Variant = value.get("emblem")
	if color is String and color in COLORS and emblem is String and emblem_mask(emblem) >= 0:
		return {"color": color, "emblem": emblem}
	return {}


static func fallback(owner: int) -> Dictionary:
	if owner <= 0:
		return {}
	return {"color": "blue" if owner == 1 else "red", "emblem": "none"}


static func cloth(color: String) -> Array:
	return RAMP.get(color, RAMP["blue"])


static func custom_emblem(mask: int) -> String:
	return CUSTOM_PREFIX + ("%013x" % mask)


static func emblem_mask(emblem: String) -> int:
	if PRESET_MASKS.has(emblem):
		return PRESET_MASKS[emblem]
	if not emblem.begins_with(CUSTOM_PREFIX):
		return -1
	var hex := emblem.trim_prefix(CUSTOM_PREFIX)
	if hex.length() != 13 or not hex.is_valid_hex_number():
		return -1
	var mask := hex.hex_to_int()
	return mask if mask >= 0 and mask < (1 << PIXEL_COUNT) and custom_emblem(mask) == emblem else -1


static func sessions_for(node: Node) -> Node:
	return node.get_node_or_null("/root/Flagoria/PlayerSessions") if node.is_inside_tree() else null


static func for_node(node: Node, owner: int) -> Dictionary:
	var sessions := sessions_for(node)
	return sessions.appearance_for(owner) if sessions != null else fallback(owner)
