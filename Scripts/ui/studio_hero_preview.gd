extends Node2D

const LIBRARY := preload("res://data/animations/hero_sword.tres")
const DIRECTIONS := ["Down", "Left", "Right", "Up"]

var _duration := 0.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var weapon: Node2D = $weapon
@onready var player: AnimationPlayer = $AnimationPlayer
@onready var shape: CollisionShape2D = $weapon/sword/CollisionShape2D
@onready var outline: Node2D = $HitOutline


func _ready() -> void:
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	outline.draw.connect(_draw_hit_outline)


func select_direction(index: int) -> float:
	sprite.frame_coords = Vector2i(0, index)
	var animation := StringName("attack" + DIRECTIONS[index])
	player.play(animation)
	player.advance(0.0)
	_duration = LIBRARY.get_animation(animation).length
	return _duration


func scrub(seconds: float) -> void:
	player.seek(minf(seconds, maxf(0.0, _duration - 0.000001)), true)
	weapon.visible = seconds < _duration
	outline.queue_redraw()


func _draw_hit_outline() -> void:
	if not weapon.visible:
		return
	var half_size := (shape.shape as RectangleShape2D).size * 0.5
	var corners := PackedVector2Array()
	for corner in [
		Vector2(-half_size.x, -half_size.y),
		Vector2(half_size.x, -half_size.y),
		Vector2(half_size.x, half_size.y),
		Vector2(-half_size.x, half_size.y),
		Vector2(-half_size.x, -half_size.y),
	]:
		corners.append(outline.to_local(shape.to_global(corner)))
	outline.draw_polyline(corners, Color(1.0, 0.72, 0.36), 0.35, true)
