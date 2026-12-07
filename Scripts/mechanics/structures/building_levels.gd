class_name BuildingLevels
extends RefCounted
## Upgrade prices and production rates. Saved placements count upgrades from zero.

const TOWER_COSTS := [Vector2i(10, 8), Vector2i(20, 16)]

const PROFILES := {
	"mine":
	{
		"costs": [Vector2i(25, 15), Vector2i(45, 25)],
		"cycle": &"mine.cycle_seconds",
		"output": &"mine.stone_per_cycle",
	},
	"sawmill":
	{
		"costs": [Vector2i(20, 10), Vector2i(40, 20)],
		"cycle": &"sawmill.cycle_seconds",
		"output": &"sawmill.wood_per_cycle",
	},
	DefenseStats.WOOD: {"costs": TOWER_COSTS},
	DefenseStats.BALLISTA: {"costs": TOWER_COSTS},
}


static func supports(kind: String) -> bool:
	return PROFILES.has(kind) and PROFILES[kind].has("output")


static func valid_upgrade(kind: String, upgrade: int) -> bool:
	return upgrade > 0 and PROFILES.has(kind) and upgrade <= PROFILES[kind]["costs"].size()


static func price(kind: String, upgrade: int) -> Vector2i:
	return PROFILES[kind]["costs"][upgrade - 1] if valid_upgrade(kind, upgrade) else Vector2i.ZERO


static func per_minute(kind: String, upgrade: int) -> float:
	var profile: Dictionary = PROFILES[kind]
	return 60.0 * Tuning.value(profile["output"]) * (upgrade + 1) / Tuning.value(profile["cycle"])
