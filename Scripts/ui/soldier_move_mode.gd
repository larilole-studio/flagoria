class_name SoldierMoveMode
extends CanvasLayer
## Local one-shot map gesture and tooltip for aimed soldier orders.

const NODE_NAME := "SoldierMoveMode"
const HINTS := {
	"move": ["Move to", "Long-press the map"],
	"attack": ["Attack", "Long-press an enemy"],
	"guard": ["Guard", "Long-press a position"]
}
const HOLD_SECONDS := 0.45
const DRAG_SLOP := 8.0
const NO_POINTER := -2
const MOUSE := -1

var active := false
var hud_at: Callable
var anchor_at: Callable
var send_destination: Callable

var _banner: WorldTooltip
var _title: Label
var _hint: Label
var _cancel_button: Button
var _pointer := NO_POINTER
var _pressed_at := Vector2.ZERO
var _remaining := 0.0


func _ready() -> void:
	layer = 7
	_banner = WorldTooltip.new()
	_banner.name = "Banner"
	add_child(_banner)
	# Keep the map available under the instructions. Only Cancel claims a tap.
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := VBoxContainer.new()
	row.name = "Actions"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(row)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 13)
	row.add_child(_title)
	var separator := HSeparator.new()
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(separator)
	_hint = Label.new()
	_hint.add_theme_color_override("font_color", WorldTooltip.ACCENT)
	row.add_child(_hint)
	_cancel_button = Button.new()
	_cancel_button.name = "Cancel"
	_cancel_button.text = "Cancel"
	_cancel_button.focus_mode = Control.FOCUS_NONE
	_cancel_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_cancel_button.pressed.connect(cancel)
	row.add_child(_cancel_button)
	_banner.register_action(_cancel_button)
	_banner.hide()
	set_process(false)


func arm(order := "move") -> void:
	_title.text = HINTS[order][0]
	_hint.text = HINTS[order][1]
	_pointer = NO_POINTER
	_remaining = 0.0
	active = true
	_banner.show()
	_banner.place_at(anchor_at.call())
	set_process(true)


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
	elif pointer == _pointer:
		get_viewport().set_input_as_handled()
		_pointer = NO_POINTER
		_remaining = 0.0


func _drag(pointer: int, at: Vector2) -> void:
	if pointer != _pointer:
		return
	get_viewport().set_input_as_handled()
	if at.distance_to(_pressed_at) > DRAG_SLOP:
		_remaining = 0.0


func _process(delta: float) -> void:
	_banner.place_at(anchor_at.call())
	if get_tree().has_group(RadialMenu.INPUT_CAPTURE_GROUP):
		_pointer = NO_POINTER
		_remaining = 0.0
	if _pointer == NO_POINTER or _remaining <= 0.0:
		return
	_remaining -= delta
	if _remaining <= 0.0 and send_destination.call(_pressed_at):
		complete_destination()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		cancel()
