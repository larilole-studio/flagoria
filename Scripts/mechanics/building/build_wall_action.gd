class_name BuildWallAction
extends RefCounted
## The Wall tool's explicit action and current mode.

var _button: Button
var _caption: Label
var _mode: Label


func setup(hud: CanvasLayer, action: Callable) -> void:
	_button = Button.new()
	_button.name = "WallAction"
	_button.add_to_group(&"precise_hud_hit")
	_button.hide()
	hud.add_child(_button)
	_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_button.offset_left = -RoundHudStyle.HIT / 2.0
	_button.offset_top = -56.0
	_button.pressed.connect(action)
	_caption = _add_label(RoundHudStyle.HIT - 1.0)
	_mode = _add_label(-14.0)


func refresh(shown: bool, state: int, pending: bool, valid: bool) -> void:
	if _button == null:
		return
	_button.visible = shown
	if not shown:
		return
	var action: String = ["Place", "Extend", "Position"][state]
	if _caption.text != action:
		var sprite := "rotate" if state == 2 else "pick_wall"
		RoundHudStyle.apply_disc(
			_button, sprite, RoundHudStyle.HIT, RoundHudStyle.RUN_SIZE, state != 2
		)
		RoundHudStyle.refresh_toggle(_button, state == 1)
		_button.tooltip_text = action
		_caption.text = action
	_button.disabled = state == 0 and (pending or not valid)
	_mode.text = (
		"Waiting for host"
		if pending
		else ["Position starter", "Starter placed", "Extend wall"][state]
	)


func _add_label(top: float) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	RoundHudStyle.apply_label(label, 10)
	_button.add_child(label)
	label.position = Vector2(-40.0, top)
	label.size.x = RoundHudStyle.HIT + 80.0
	return label
