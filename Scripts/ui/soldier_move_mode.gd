class_name SoldierMoveMode
extends CanvasLayer
## Local one-shot map gesture and banner for aimed soldier orders.

const NODE_NAME := "SoldierMoveMode"
const DRAG_SLOP := 8.0
const NO_POINTER := -2
const MOUSE := -1

var active := false
var hud_at: Callable
var send_destination: Callable
var hold_here: Callable

var _banner: PanelContainer
var _label: Label
var _hold_button: Button
var _pointer := NO_POINTER
var _pressed_at := Vector2.ZERO
var _dragged := false
var _order := ""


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
	_label.add_theme_font_size_override("font_size", 9)
	_label.add_theme_color_override("font_color", RadialMenu.GOLD)
	row.add_child(_label)
	_hold_button = _button(row, "Hold", "Hold here", hold_here)
	_button(row, "Cancel", "Cancel", cancel)
	_banner.resized.connect(_position_banner)
	get_viewport().size_changed.connect(_position_banner)
	_position_banner()
	_banner.hide()


func arm(order: String, prompt: String, offer_hold_here: bool) -> void:
	_order = order
	_label.text = prompt
	_hold_button.visible = order == "guard" and offer_hold_here
	_pointer = NO_POINTER
	active = true
	_banner.show()


func cancel() -> void:
	_pointer = NO_POINTER
	complete_destination()


func complete_destination() -> void:
	active = false
	_banner.hide()


func _input(event: InputEvent) -> void:
	if not active or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if get_tree().has_group(RadialMenu.INPUT_CAPTURE_GROUP):
		_pointer = NO_POINTER
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()
	elif event is InputEventScreenTouch:
		if event.canceled:
			if event.index == _pointer:
				_pointer = NO_POINTER
		else:
			_press(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_press(MOUSE, event.position, event.pressed)
	elif event is InputEventMouseMotion:
		_drag(MOUSE, event.position)


func _press(pointer: int, at: Vector2, pressed: bool) -> void:
	if pressed:
		if _banner.get_global_rect().has_point(at) or hud_at.call(at):
			return
		get_viewport().set_input_as_handled()
		if _pointer != NO_POINTER:
			_dragged = true
			return
		_pointer = pointer
		_pressed_at = at
		_dragged = false
	elif pointer == _pointer:
		get_viewport().set_input_as_handled()
		_pointer = NO_POINTER
		if (
			not _dragged
			and at.distance_to(_pressed_at) <= DRAG_SLOP
			and not _banner.get_global_rect().has_point(at)
			and not hud_at.call(at)
			and send_destination.call(at, _order)
		):
			complete_destination()


func _drag(pointer: int, at: Vector2) -> void:
	if pointer == _pointer:
		get_viewport().set_input_as_handled()
		_dragged = _dragged or at.distance_to(_pressed_at) > DRAG_SLOP


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		cancel()


func _position_banner() -> void:
	_banner.position = Vector2(
		(get_viewport().get_visible_rect().size.x - _banner.size.x) / 2.0, 36
	)


func _button(row: HBoxContainer, id: String, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(34, 28)
	button.add_theme_font_override("font", RadialMenu.PIXEL_FONT)
	button.add_theme_font_size_override("font_size", 9)
	button.add_theme_stylebox_override("normal", _frame(RadialMenu.FACE, RadialMenu.SAGE))
	button.add_theme_stylebox_override("hover", _frame(RadialMenu.FACE, RadialMenu.GOLD))
	button.add_theme_stylebox_override("pressed", _frame(RadialMenu.SELECTED_FACE, RadialMenu.GOLD))
	button.pressed.connect(action)
	row.add_child(button)
	return button


func _frame(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 4.0)
	return style
