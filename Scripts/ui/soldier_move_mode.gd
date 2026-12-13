class_name SoldierMoveMode
extends CanvasLayer
## Local one-shot map gesture and banner for aimed soldier orders.

const NODE_NAME := "SoldierMoveMode"
const HINTS := {
	"move": "Move to — long-press the map",
	"attack": "Attack — long-press an enemy",
	"guard": "Guard — long-press a position"
}
const HOLD_SECONDS := 0.45
const DRAG_SLOP := 8.0
const NO_POINTER := -2
const MOUSE := -1

var active := false
var hud_at: Callable
var send_destination: Callable

var _banner: PanelContainer
var _label: Label
var _cancel_button: Button
var _pointer := NO_POINTER
var _pressed_at := Vector2.ZERO
var _remaining := 0.0


func _ready() -> void:
	layer = 7
	_banner = PanelContainer.new()
	_banner.name = "Banner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_stylebox_override("panel", _frame(RadialMenu.INK, RadialMenu.SAGE))
	add_child(_banner)
	var row := HBoxContainer.new()
	row.name = "Actions"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_banner.add_child(row)
	_label = Label.new()
	_label.add_theme_font_override("font", RadialMenu.PIXEL_FONT)
	_label.add_theme_font_size_override("font_size", 8)
	_label.add_theme_color_override("font_color", RadialMenu.GOLD)
	row.add_child(_label)
	_cancel_button = Button.new()
	_cancel_button.name = "Cancel"
	_cancel_button.text = "Cancel"
	_cancel_button.focus_mode = Control.FOCUS_NONE
	_cancel_button.custom_minimum_size.y = 24
	_cancel_button.add_theme_font_override("font", RadialMenu.PIXEL_FONT)
	_cancel_button.add_theme_font_size_override("font_size", 8)
	_cancel_button.add_theme_stylebox_override("normal", _frame(RadialMenu.FACE, RadialMenu.SAGE))
	_cancel_button.add_theme_stylebox_override("hover", _frame(RadialMenu.FACE, RadialMenu.GOLD))
	_cancel_button.add_theme_stylebox_override(
		"pressed", _frame(RadialMenu.SELECTED_FACE, RadialMenu.GOLD)
	)
	_cancel_button.pressed.connect(cancel)
	row.add_child(_cancel_button)
	_banner.resized.connect(_position_banner)
	get_viewport().size_changed.connect(_position_banner)
	_position_banner()
	_banner.hide()
	set_process(false)


func arm(order := "move") -> void:
	_label.text = HINTS[order]
	_pointer = NO_POINTER
	set_process(false)
	active = true
	_banner.show()


func cancel() -> void:
	_pointer = NO_POINTER
	_disarm()


func complete_destination() -> void:
	# Acknowledgement can arrive before release. Keep the pointer captured.
	_disarm()


func _disarm() -> void:
	active = false
	set_process(false)
	if is_instance_valid(_banner):
		_banner.hide()


func _input(event: InputEvent) -> void:
	if get_tree().has_group(RadialMenu.INPUT_CAPTURE_GROUP):
		return
	if (not active and _pointer == NO_POINTER) or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event.is_action_pressed("ui_cancel") and active:
		get_viewport().set_input_as_handled()
		cancel()
	elif event is InputEventScreenTouch:
		_press(event.index, event.position, event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_press(MOUSE, event.position, event.pressed)
	elif event is InputEventMouseMotion:
		_drag(MOUSE, event.position)


func _press(pointer: int, at: Vector2, pressed: bool) -> void:
	if pressed:
		if _cancel_button.get_global_rect().has_point(at) or hud_at.call(at):
			return
		get_viewport().set_input_as_handled()
		if active and _pointer == NO_POINTER:
			_pointer = pointer
			_pressed_at = at
			_remaining = HOLD_SECONDS
			set_process(true)
	elif pointer == _pointer:
		get_viewport().set_input_as_handled()
		_pointer = NO_POINTER
		set_process(false)


func _drag(pointer: int, at: Vector2) -> void:
	if pointer != _pointer:
		return
	get_viewport().set_input_as_handled()
	if at.distance_to(_pressed_at) > DRAG_SLOP:
		set_process(false)


func _process(delta: float) -> void:
	if get_tree().has_group(RadialMenu.INPUT_CAPTURE_GROUP):
		_pointer = NO_POINTER
		set_process(false)
		return
	_remaining -= delta
	if _remaining <= 0.0:
		set_process(false)
		if send_destination.call(_pressed_at):
			complete_destination()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		cancel()


func _position_banner() -> void:
	_banner.position = Vector2(
		(get_viewport().get_visible_rect().size.x - _banner.size.x) / 2.0, 12
	)


func _frame(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 4.0)
	return style
