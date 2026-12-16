class_name DefenseStats
extends RefCounted
## Defaults for the defense tower. Firing offsets use the match's
## range, damage and cooldown settings as the wooden tower baseline.

const WOOD := "tower_wood"
const LEGACY_BALLISTA := "tower_ballista"
const BALLISTA_LEVEL := 2
const LEGACY_BALLISTA_HP := 64

const TYPES := {
	WOOD: {"reach": 0.0, "damage": 0, "cooldown": 0.0, "health": 40, "cost": Vector2i(24, 0)},
}
# Cumulative bonuses by stored upgrade count, independent of match settings.
const LEVEL_BONUSES := [
	{"reach": 16.0, "damage": 1, "health": 20},
	{"reach": 48.0, "damage": 2, "health": 64},
]


static func for_kind(kind: String, level := 0) -> Dictionary:
	var base: Dictionary = TYPES.get(kind, TYPES[WOOD])
	if level <= 0 or level > LEVEL_BONUSES.size() or not TYPES.has(kind):
		return base
	var bonus: Dictionary = LEVEL_BONUSES[level - 1]
	return {
		"reach": base["reach"] + bonus["reach"],
		"damage": base["damage"] + bonus["damage"],
		"cooldown": 0.9 if level == BALLISTA_LEVEL else base["cooldown"],
		"health": base["health"] + bonus["health"],
		"cost": base["cost"],
	}
