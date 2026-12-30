class_name MobPressure
extends RefCounted
## The host samples the curve when it spawns a mob. Existing mobs keep their stats.

var damage: int
var chase_radius: float
var pack_size: int
var tough_share: float
var routine_hp: int


static func at(_seconds: float) -> MobPressure:
	var pressure := MobPressure.new()
	pressure.damage = int(Tuning.value(&"mobs.early_damage"))
	pressure.chase_radius = Tuning.value(&"mobs.early_chase_radius")
	pressure.pack_size = int(Tuning.value(&"mobs.early_pack_size"))
	pressure.tough_share = Tuning.value(&"mobs.early_tough_share")
	pressure.routine_hp = int(Tuning.value(&"mobs.early_routine_hp"))
	return pressure
