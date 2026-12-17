class_name BoltTiming
extends Resource

@export var speed: float
@export var max_flight_seconds: float
@export var impact_seconds: float


func step_position(from: Vector2, target: Vector2, delta: float) -> Vector2:
	return from.move_toward(target, speed * delta)
