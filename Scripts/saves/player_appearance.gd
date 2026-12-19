class_name PlayerAppearance
extends RefCounted

const COLORS := ["blue", "red"]
const EMBLEMS := ["none", "diamond"]


static func validated(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var color: Variant = value.get("color")
	var emblem: Variant = value.get("emblem")
	if color is String and color in COLORS and emblem is String and emblem in EMBLEMS:
		return {"color": color, "emblem": emblem}
	return {}


static func fallback(owner: int) -> Dictionary:
	if owner <= 0:
		return {}
	return {"color": "blue" if owner == 1 else "red", "emblem": "none"}
