class_name RemoteMovement
extends RefCounted

const BUFFER_SECONDS := 0.25
const SPEED_SLACK := 1.10
const STRIDE := 2.0

var _last_us := 0
var _distance_left := 0.0


func reset(now: int, speed: float) -> void:
	_last_us = now
	_distance_left = speed * SPEED_SLACK * BUFFER_SECONDS


func accepts(from: Vector2, to: Vector2, now: int, speed: float, traversable: Callable) -> bool:
	if not to.is_finite():
		return false
	var rate := speed * SPEED_SLACK
	var elapsed := maxf(0.0, (now - _last_us) / 1_000_000.0)
	_last_us = now
	_distance_left = minf(rate * BUFFER_SECONDS, _distance_left + rate * elapsed)
	var distance := from.distance_to(to)
	if distance > _distance_left:
		return false
	if distance == 0.0:
		return true
	var steps := ceili(distance / STRIDE)
	for step in range(1, steps + 1):
		if not traversable.call(from.lerp(to, float(step) / steps)):
			return false
	_distance_left -= distance
	return true
