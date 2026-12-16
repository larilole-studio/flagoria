extends Node2D

const LIBRARY := preload("res://data/animations/hero_sword.tres")
const DIRECTIONS := ["Down", "Left", "Right", "Up"]

var draft: AnimationLibrary
var _duration := 0.0
var _selected: StringName

@onready var sprite: Sprite2D = $Sprite2D
@onready var weapon: Node2D = $weapon
@onready var player: AnimationPlayer = $AnimationPlayer
@onready var shape: CollisionShape2D = $weapon/sword/CollisionShape2D
@onready var outline: Node2D = $HitOutline


func _ready() -> void:
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	outline.draw.connect(_draw_hit_outline)
	var library := (
		ResourceLoader.load(source_path(), "", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
	)
	reload_draft(library)


func reload_draft(library: AnimationLibrary) -> void:
	draft = library
	player.remove_animation_library("")
	player.add_animation_library("", draft)


func source_path() -> String:
	return LIBRARY.resource_path


func select_direction(index: int) -> float:
	sprite.frame_coords = Vector2i(0, index)
	var animation := StringName("attack" + DIRECTIONS[index])
	_selected = animation
	player.play(animation)
	player.advance(0.0)
	_duration = draft.get_animation(animation).length
	return _duration


func resize_swing(duration: float) -> void:
	var swing := draft.get_animation(_selected)
	var factor := duration / swing.length
	for track in swing.get_track_count():
		var count := swing.track_get_key_count(track)
		var indices := range(count - 1, -1, -1) if factor > 1.0 else range(count)
		for key in indices:
			swing.track_set_key_time(track, key, swing.track_get_key_time(track, key) * factor)
	swing.length = duration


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
