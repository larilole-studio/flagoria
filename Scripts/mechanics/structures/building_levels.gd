class_name BuildingLevels
extends RefCounted
## Upgrade prices and production rates. Saved placements count upgrades from zero.

const FORGE_PRICE := Vector2i(5, 0)
const FORGE_HALF_HEARTS := 2

const CASTLE_MAX_LEVEL := 15
const CASTLE_HP_PER_UPGRADE := 5
const CASTLE_TIER_SIZE := 5

const MAX_PRODUCTION_LEVEL := 15
const LEVELS_PER_PRODUCTION_TIER := 5

const PROFILES := {
	"mine":
	{
		"first_cost": Vector2i(25, 15),
		"cycle": &"mine.cycle_seconds",
		"output": &"mine.stone_per_cycle",
	},
	"sawmill":
	{
		"first_cost": Vector2i(20, 10),
		"cycle": &"sawmill.cycle_seconds",
		"output": &"sawmill.wood_per_cycle",
	},
	"castle": {"forge": true},
	"barracks": {"costs": [Vector2i(25, 20)], "forge": true},
	DefenseStats.WOOD: {},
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
	if upgrade <= 0 or not PROFILES.has(kind):
		return false
	if kind == "castle":
		return upgrade < CASTLE_MAX_LEVEL
	if kind == DefenseStats.WOOD:
		return upgrade < DefenseStats.MAX_LEVEL
	if is_producer(kind):
		return upgrade < MAX_PRODUCTION_LEVEL
	return upgrade <= PROFILES[kind]["costs"].size()


static func price(kind: String, upgrade: int) -> Vector2i:
	if not valid_upgrade(kind, upgrade):
		return Vector2i.ZERO
	if kind == "castle":
		return Vector2i(40, 30) + (upgrade - 1) * Vector2i(5, 4)
	if kind == DefenseStats.WOOD:
		return upgrade * Vector2i(10, 8)
	if is_producer(kind):
		return PROFILES[kind]["first_cost"] + Vector2i(20, 10) * (upgrade - 1)
	return PROFILES[kind]["costs"][upgrade - 1]


static func castle_tier(upgrade: int) -> int:
	@warning_ignore("integer_division")
	return 1 + clampi(upgrade, 0, CASTLE_MAX_LEVEL - 1) / CASTLE_TIER_SIZE


@warning_ignore("integer_division")
static func production_tier(upgrade: int) -> int:
	return 1 + upgrade / LEVELS_PER_PRODUCTION_TIER


static func cycle_seconds(kind: String) -> float:
	return Tuning.value(PROFILES[kind]["cycle"])


static func per_cycle(kind: String, upgrade: int) -> int:
	return int(Tuning.value(PROFILES[kind]["output"])) * (upgrade + 1)


static func per_minute(kind: String, upgrade: int) -> float:
	return 60.0 * per_cycle(kind, upgrade) / cycle_seconds(kind)
