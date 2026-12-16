class_name MobTiming
extends Resource
## Shared sprite cadence and host attack timing, with durations in seconds.

@export var animations: Dictionary[String, MobAnimationCadence] = {}
@export var contact_pause: float
@export var spitter_windup: float
@export var spitter_cooldown: float
