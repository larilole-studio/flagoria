class_name BombShot
extends RefCounted
## Geometry shared by host resolution and the pot drawn on each peer.

const VERTICAL_SCALE := 0.6
const TIMING: BombTiming = preload("res://data/projectiles/bomb.tres")


static func landing(origin: Vector2, reach: Vector2, max_range: float) -> Vector2:
	return origin + reach.limit_length(max_range)


static func travel_seconds(distance: float, timing: BombTiming = TIMING) -> float:
	return clampf(distance / timing.speed, timing.min_flight_seconds, timing.max_flight_seconds)


static func arc_point(
	origin: Vector2, end: Vector2, progress: float, timing: BombTiming = TIMING
) -> Vector2:
	var t := clampf(progress, 0.0, 1.0)
	return origin.lerp(end, t) + Vector2.UP * (4.0 * timing.arc_height * t * (1.0 - t))


static func radii(radius: float) -> Vector2:
	return Vector2(radius, radius * VERTICAL_SCALE)


static func contains(center: Vector2, radius: float, point: Vector2) -> bool:
	return ((point - center) / radii(radius)).length_squared() <= 1.0
