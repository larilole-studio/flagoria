extends Sprite2D

var _clock: Node


func _enter_tree() -> void:
	_clock = get_node("/root/DayNight")
	_clock.shadow_opacity_changed.connect(_set_opacity)
	_set_opacity(_clock.shadow_opacity())


func _exit_tree() -> void:
	_clock.shadow_opacity_changed.disconnect(_set_opacity)


func _set_opacity(opacity: float) -> void:
	self_modulate.a = opacity
