class_name BuildPlacementRotate
extends RefCounted
## Round rotate control for footprint placement previews (#493).

var quarter_turns := 0
var _button: Button


func reset() -> void:
	quarter_turns = 0


func step_cw() -> void:
	quarter_turns = posmod(quarter_turns + 1, 4)


func ensure(hud: CanvasLayer, theme: Theme) -> Button:
	if _button != null:
		return _button
	_button = hud.get_node_or_null("FootprintRotateButton") as Button
	if _button == null:
		_button = Button.new()
		_button.name = "FootprintRotateButton"
		_button.theme = theme
		_button.tooltip_text = "Rotate"
		RoundHudStyle.apply_disc(_button, "rotate")
		_button.mouse_filter = Control.MOUSE_FILTER_STOP
		_button.add_to_group(&"precise_hud_hit")
		hud.add_child(_button)
		_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_button.offset_left = -RoundHudStyle.HIT / 2.0
		_button.offset_top = -RoundHudStyle.HIT - 4.0
		_button.reset_size()
	_button.visible = false
	return _button


func connect_pressed(callable: Callable) -> void:
	if _button != null and not _button.pressed.is_connected(callable):
		_button.pressed.connect(callable)


func set_visible(show: bool) -> void:
	if _button != null:
		_button.visible = show
