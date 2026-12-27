class_name BuildingLevels
extends RefCounted
## Upgrade prices and production rates. Saved placements count upgrades from zero.

const FORGE_PRICE := Vector2i(5, 0)
const FORGE_HALF_HEARTS := 2

const TOWER_COSTS := [Vector2i(10, 8), Vector2i(20, 16)]

const PROFILES := {
	"mine":
	{
		"costs": [Vector2i(25, 15), Vector2i(45, 25), Vector2i(65, 35)],
		"cycle": &"mine.cycle_seconds",
		"output": &"mine.stone_per_cycle",
	},
	"sawmill":
	{
		"costs": [Vector2i(20, 10), Vector2i(40, 20), Vector2i(60, 30)],
		"cycle": &"sawmill.cycle_seconds",
		"output": &"sawmill.wood_per_cycle",
	},
	"castle": {"costs": [Vector2i(40, 30)], "forge": true},
	"barracks": {"costs": [Vector2i(25, 20)], "forge": true},
	DefenseStats.WOOD: {"costs": TOWER_COSTS},
}


static func supports(kind: String) -> bool:
	return is_producer(kind) or has_forge(kind)


static func is_producer(kind: String) -> bool:
	return PROFILES.get(kind, {}).has("output")


static func has_forge(kind: String) -> bool:
	return PROFILES.get(kind, {}).has("forge")


static func can_forge(kind: String, upgrade: int) -> bool:
	return has_forge(kind) and valid_upgrade(kind, upgrade)


static func valid_upgrade(kind: String, upgrade: int) -> bool:
	return upgrade > 0 and PROFILES.has(kind) and upgrade <= PROFILES[kind]["costs"].size()


static func price(kind: String, upgrade: int) -> Vector2i:
	return PROFILES[kind]["costs"][upgrade - 1] if valid_upgrade(kind, upgrade) else Vector2i.ZERO


static func per_minute(kind: String, upgrade: int) -> float:
	var profile: Dictionary = PROFILES[kind]
	return 60.0 * Tuning.value(profile["output"]) * (upgrade + 1) / Tuning.value(profile["cycle"])
