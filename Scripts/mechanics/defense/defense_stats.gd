class_name DefenseStats
extends RefCounted
## Defaults for the defense tower. Firing offsets use the match's
## range, damage and cooldown settings as the wooden tower baseline.

const WOOD := "tower_wood"
const LEGACY_BALLISTA := "tower_ballista"
const MAX_LEVEL := 15
const LEVELS_PER_TIER := 5
const BALLISTA_LEVEL := 2
const LEGACY_BALLISTA_HP := 64

const TYPES := {
	WOOD: {"reach": 0.0, "damage": 0, "cooldown": 0.0, "health": 40, "cost": Vector2i(24, 0)},
}
# Cumulative bonuses by stored upgrade count, independent of match settings.
const BALLISTA_REACH := 48.0
const BALLISTA_HEALTH := 64
const BALLISTA_COOLDOWN := 0.9
const SIEGE_UPGRADE := 5
const HEAVY_SIEGE_UPGRADE := 10

@warning_ignore("integer_division")
static func tier(upgrade: int) -> int:
	return 1 + clampi(upgrade, 0, MAX_LEVEL - 1) / LEVELS_PER_TIER


static func health_bonus(kind: String, upgrade: int) -> int:
	if kind != WOOD or upgrade <= 0:
		return 0
	if upgrade == 1:
		return 20
	return BALLISTA_HEALTH + (mini(upgrade, MAX_LEVEL - 1) - BALLISTA_LEVEL) * 24


static func wall_damage(kind: String, upgrade: int) -> int:
	if kind != WOOD or upgrade < SIEGE_UPGRADE:
		return 0
	return 10 if upgrade >= HEAVY_SIEGE_UPGRADE else 6


static func for_kind(kind: String, level := 0) -> Dictionary:
	var base: Dictionary = TYPES.get(kind, TYPES[WOOD])
	if level <= 0 or not TYPES.has(kind):
		return base
	var upgrade := mini(level, MAX_LEVEL - 1)
	var heavy_steps := maxi(0, upgrade - BALLISTA_LEVEL)
	return {
		"reach": 16.0 if upgrade == 1 else BALLISTA_REACH + heavy_steps * 8.0,
		"damage": BALLISTA_LEVEL if upgrade >= SIEGE_UPGRADE else upgrade,
		"cooldown": 0.0 if upgrade == 1 else BALLISTA_COOLDOWN - heavy_steps * 0.09,
		"health": int(base["health"]) + health_bonus(kind, upgrade),
		"cost": base["cost"],
	}
