class_name SpitTiming
extends Resource

@export var speed: float
@export var flight_range: float
@export var impact_seconds: float


func step_distance(delta: float, distance_left: float) -> float:
	return minf(speed * delta, distance_left)
