class_name SoldierStats
extends RefCounted
## Defaults for barracks soldier training, movement, and combat (#553, #554).

## Default training wood used by the soldier-versus-peer drive fixture.
const TRAIN_WOOD := Tuning.DEFAULT_TRAINING_WOOD
const ARMOUR_BARRACKS_LEVEL := 2
const ARMOUR_COST := Vector2i(0, 60)
const ARMOURED_HP := 10
const FOLLOW_STOP := 20.0
const HIT_EVERY := 0.6


static func member_hp(armoured: bool) -> int:
	return ARMOURED_HP if armoured else MobCatalog.stat(MobCatalog.SOLDIER, "hp")
