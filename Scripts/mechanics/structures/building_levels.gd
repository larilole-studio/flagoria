class_name BuildingLevels
extends RefCounted
## Production building level data. Saved placements count upgrades from zero.

const PROFILES := {
	"mine":
	{
		"costs": [Vector2i(25, 15), Vector2i(45, 25)],
		"cycle": &"mine.cycle_seconds",
		"output": &"mine.stone_per_cycle",
		"resource": "stone",
	},
	"sawmill":
	{
		"costs": [Vector2i(20, 10), Vector2i(40, 20)],
		"cycle": &"sawmill.cycle_seconds",
		"output": &"sawmill.wood_per_cycle",
		"resource": "wood",
	},
}


static func supports(kind: String) -> bool:
	return PROFILES.has(kind)


static func valid_upgrade(kind: String, upgrade: int) -> bool:
	return upgrade > 0 and supports(kind) and upgrade <= PROFILES[kind]["costs"].size()


static func price(kind: String, upgrade: int) -> Vector2i:
	return PROFILES[kind]["costs"][upgrade - 1] if valid_upgrade(kind, upgrade) else Vector2i.ZERO


static func per_minute(kind: String, upgrade: int) -> float:
	var profile: Dictionary = PROFILES[kind]
	return 60.0 * Tuning.value(profile["output"]) * (upgrade + 1) / Tuning.value(profile["cycle"])


static func resource_label(kind: String) -> String:
	return PROFILES[kind]["resource"]
