extends Node2D

const LIBRARY := preload("res://data/animations/hero_sword.tres")
const DIRECTIONS := ["Down", "Left", "Right", "Up"]

@onready var sprite: Sprite2D = $Sprite2D
@onready var weapon: Node2D = $weapon
@onready var sword: Area2D = $weapon/sword
@onready var player: AnimationPlayer = $AnimationPlayer
@onready var shape: CollisionShape2D = $weapon/sword/CollisionShape2D


func _ready() -> void:
	sword.collision_layer = 0
	sword.monitorable = false
	sword.monitoring = false
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func select_direction(index: int) -> float:
	sprite.frame_coords = Vector2i(0, index)
	var animation := StringName("attack" + DIRECTIONS[index])
	player.play(animation)
	player.advance(0.0)
	return LIBRARY.get_animation(animation).length


func scrub(seconds: float) -> void:
	player.seek(seconds, true)
	var active := seconds < player.get_animation(player.current_animation).length
	weapon.visible = active
	queue_redraw()


func _draw() -> void:
	if not is_node_ready() or not weapon.visible:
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
		corners.append(to_local(shape.to_global(corner)))
	draw_polyline(corners, Color(1.0, 0.72, 0.36), 0.35, true)
