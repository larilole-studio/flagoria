class_name MobSpitProjectile
extends Node2D

signal finished(shot: MobSpitProjectile)

const TIMING: SpitTiming = preload("res://data/projectiles/spit.tres")
const COLOR := Color("#d8a7de")

@export var impacted := false:
	set(value):
		impacted = value
		queue_redraw()

var heading := Vector2.ZERO
var damage := Mob.CONTACT_DAMAGE
var _impact_left := TIMING.impact_seconds
var _distance_left := TIMING.flight_range


func reset_for_pool() -> void:
	set_physics_process(false)
	position = Vector2.ZERO
	heading = Vector2.ZERO
	damage = Mob.CONTACT_DAMAGE
	impacted = false
	_impact_left = TIMING.impact_seconds
	_distance_left = TIMING.flight_range


func _ready() -> void:
	set_physics_process(multiplayer.is_server())


func _physics_process(delta: float) -> void:
	if impacted:
		_impact_left -= delta
		if _impact_left <= 0.0:
			finished.emit(self)
		return
	var travel := TIMING.step_distance(delta, _distance_left)
	var from := global_position
	var to := from + heading * travel
	var ray := PhysicsRayQueryParameters2D.create(from, to, AttackAim.TERRAIN_MASK)
	ray.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	var player := hit.get("collider") as CharacterBody2D
	if player != null:
		var health := player.get_node_or_null("Health") as PlayerHealth
		if health != null:
			health.take_damage(damage)
	_distance_left -= travel
	if not hit.is_empty():
		global_position = hit.position
		impacted = true
	elif _distance_left <= 0.0:
		finished.emit(self)
	else:
		global_position = to


func _draw() -> void:
	draw_shot(self, Vector2.ZERO, impacted)


static func draw_shot(canvas: Node2D, center: Vector2, impact: bool) -> void:
	if impact:
		canvas.draw_rect(Rect2(center + Vector2(-1, -4), Vector2(2, 8)), COLOR)
		canvas.draw_rect(Rect2(center + Vector2(-4, -1), Vector2(8, 2)), COLOR)
		canvas.draw_rect(Rect2(center + Vector2(-1, -1), Vector2(2, 2)), Color("#fff0c8"))
		return
	canvas.draw_rect(Rect2(center + Vector2(-3, -2), Vector2(6, 4)), Color("#593d58"))
	canvas.draw_rect(Rect2(center + Vector2(-2, -1), Vector2(4, 2)), COLOR)
	canvas.draw_rect(Rect2(center + Vector2(0, -1), Vector2(1, 1)), Color("#fff0c8"))
