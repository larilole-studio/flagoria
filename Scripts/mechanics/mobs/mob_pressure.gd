class_name MobPressure
extends RefCounted
## The host samples the curve when it spawns a mob. Existing mobs keep their stats.

var damage: int
var chase_radius: float
var pack_size: int
var tough_share: float
var routine_hp: int


static func at(seconds: float) -> MobPressure:
	var t := clampf(seconds / Tuning.value(&"mobs.progression_seconds"), 0.0, 1.0)
	var pressure := MobPressure.new()
	pressure.damage = roundi(_blend("damage", t))
	pressure.chase_radius = _blend("chase_radius", t)
	pressure.pack_size = roundi(_blend("pack_size", t))
	pressure.tough_share = _blend("tough_share", t)
	pressure.routine_hp = roundi(_blend("routine_hp", t))
	return pressure


static func _blend(field: String, t: float) -> float:
	return lerpf(
		Tuning.value(StringName("mobs.early_" + field)),
		Tuning.value(StringName("mobs.late_" + field)),
		t
	)
