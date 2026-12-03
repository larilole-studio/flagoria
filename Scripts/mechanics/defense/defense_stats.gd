class_name DefenseStats
extends RefCounted
## Defaults for the two buildable towers. Firing offsets use the match's
## range, damage and cooldown settings as the wooden tower baseline.

const WOOD := "tower_wood"
const BALLISTA := "tower_ballista"

const TYPES := {
	WOOD: {"reach": 0.0, "damage": 0, "cooldown": 0.0, "health": 40, "cost": Vector2i(10, 0)},
	BALLISTA: {"reach": 48.0, "damage": 1, "cooldown": 0.9, "health": 64, "cost": Vector2i(0, 14)},
}


static func for_kind(kind: String) -> Dictionary:
	return TYPES.get(kind, TYPES[WOOD])
