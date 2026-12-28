class_name ToolWheel
extends Control
## Hold-to-select sword, bomb, and chop (#574).
## A short tap swaps to the previous tool. Hold or drag to open the centered
## radial, then release to equip the direction selected by the gesture.

signal interact_requested(enabled: bool)

enum Tool { SWORD, BOMB, CHOP }

const TAP_MS := 200
const DRAG_PX := 6.0
const NAMES: PackedStringArray = ["Sword", "Bomb", "Chop"]
const DIRECT: PackedStringArray = ["tool_sword", "tool_bomb", "tool_chop"]
const _MOUSE := -2
const _RING_START := -PI * 0.5
const _RING_ORDER: Array[int] = [Tool.SWORD, Tool.CHOP, Tool.BOMB]
const _ICONS: PackedStringArray = ["wheel_sword", "wheel_bomb", "wheel_chop"]

var tool := Tool.SWORD
var previous := Tool.SWORD
var _highlight := Tool.SWORD
var _tracking := false
var _pointer := -1
var _down_msec := 0
var _down_pos := Vector2.ZERO
var _moved := false
var _applying := false
var _timer: Timer
var _button: Button
var _bomb_count := Label.new()
var _radial: RadialMenu
var _entries: Array[RadialMenu.Entry] = []
var _hit := RoundHudStyle.HIT
var _art := RoundHudStyle.SIZE


static func builds_on(args: PackedStringArray, display_name: String) -> bool:
	## False only for a headless dedicated host. Tests pass other pairs.
	return not (display_name == "headless" and args.has("--server"))


static func headless_host() -> bool:
	return not builds_on(OS.get_cmdline_user_args(), DisplayServer.get_name())


func bomb_armed() -> bool:
	return tool == Tool.BOMB


func show_bomb_count(count: int) -> void:
	_bomb_count.visible = bomb_armed()
	var caption := str(count)
	if _bomb_count.text != caption:
		_bomb_count.text = caption


func is_open() -> bool:
	return is_instance_valid(_radial) and _radial.visible


func highlighted() -> int:
	return _highlight


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	set_physics_process(false)
	_ensure_actions()
	_button = _make_disc("ToolButton")
	add_child(_button)
	_button.tooltip_text = "Sword"
	_bomb_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bomb_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bomb_count.add_theme_font_size_override("font_size", 9)
	_bomb_count.add_theme_constant_override("outline_size", 4)
	_bomb_count.add_theme_color_override("font_outline_color", Color("#161c18"))
	_button.add_child(_bomb_count)
	_bomb_count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_bomb_count.offset_left = -16
	_bomb_count.offset_top = -13
	_bomb_count.hide()
	for tool_id in _RING_ORDER:
		var art := RoundHudStyle.texture(_ICONS[tool_id] + "_normal")
		_entries.append(RadialMenu.Entry.new(NAMES[tool_id], art))
	_radial = RadialMenu.new()
	_radial.name = "ToolRadial"
	get_parent().get_parent().add_child(_radial)
	_radial.gesture.connect(_handle_input)
	_radial.dismissed.connect(_reset_gesture)
	var hud := get_parent() as CanvasLayer
	hud.visibility_changed.connect(_on_hud_visibility)
	tree_exiting.connect(_remove_radial)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_on_hold)
	add_child(_timer)
	get_viewport().size_changed.connect(_fit)
	_fit()
	_refresh_button()


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size


func place_button(pos: Vector2) -> void:
	## HudToolRow places the closed button in the customized or default slot.
	if _button == null:
		return
	_button.position = pos


func select(next: int) -> void:
	if next < Tool.SWORD or next > Tool.CHOP:
		return
	if next != tool:
		previous = tool
		tool = next
	_applying = true
	interact_requested.emit(tool == Tool.CHOP)
	_applying = false
	_refresh_button()


func follow_mode(mode: int) -> void:
	## Keep the armed tool aligned when something else sets Interaction.mode.
	if _applying:
		return
	if mode == Interaction.Mode.INTERACT:
		if tool != Tool.CHOP:
			select(Tool.CHOP)
	elif tool == Tool.CHOP:
		select(Tool.SWORD)


func quick_swap() -> void:
	if previous == tool:
		return
	select(previous)


func close() -> void:
	if is_open():
		_radial.dismiss()
	else:
		_reset_gesture()


func option_position(tool_id: int) -> Vector2:
	return _radial.option_position(_RING_ORDER.find(tool_id))


func _reset_gesture() -> void:
	_tracking = false
	_pointer = -1
	_moved = false
	if _timer != null:
		_timer.stop()
	if is_instance_valid(_button):
		_button.set_pressed_no_signal(false)


func _remove_radial() -> void:
	if is_instance_valid(_radial):
		_radial.queue_free()


func _on_hud_visibility() -> void:
	if not _hud_live():
		close()


func _input(event: InputEvent) -> void:
	if not is_open():
		_handle_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		close()


func _handle_input(event: InputEvent) -> void:
	if not _hud_live() or HudLayoutVisual.blocks_hud_actions():
		close()
		return
	if _keys(event):
		return
	if event is InputEventScreenTouch:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event.canceled and _tracking and event.index == _pointer:
			close()
		else:
			_on_touch(event)
	elif event is InputEventScreenDrag and _tracking and event.index == _pointer:
		_on_move(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not _tracking or _pointer == _MOUSE:
			_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		if _tracking and _pointer == _MOUSE:
			_on_move(event.position)
		elif is_open() and not _tracking:
			var center := get_viewport().get_visible_rect().get_center()
			_highlight_direction(event.position - center)
	elif is_open() and not _tracking and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_nudge(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_nudge(1)


func _keys(event: InputEvent) -> bool:
	if event is InputEventKey and event.echo:
		return false
	if event.is_action_pressed("tool_wheel"):
		if not _tracking:
			_show_ring(tool)
		get_viewport().set_input_as_handled()
		return true
	if event.is_action_released("tool_wheel") and is_open() and not _tracking:
		if _highlight >= 0:
			select(_highlight)
		close()
		get_viewport().set_input_as_handled()
		return true
	for i in DIRECT.size():
		if event.is_action_pressed(DIRECT[i]):
			select(i)
			close()
			get_viewport().set_input_as_handled()
			return true
	if is_open() and not _tracking:
		if event.is_action_pressed("ui_up"):
			_nudge(-1)
			return true
		if event.is_action_pressed("ui_down"):
			_nudge(1)
			return true
	return false


func _on_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_begin(event.position, event.index)
		return
	if event.index != _pointer:
		return
	_end(event.position)


func _on_mouse_button(event: InputEventMouseButton) -> void:
	if event.pressed:
		_begin(event.position, _MOUSE)
		return
	if _pointer != _MOUSE:
		return
	_end(event.position)


func _begin(pos: Vector2, pointer: int) -> void:
	if _tracking or _button == null or not _button.get_global_rect().has_point(pos):
		return
	get_viewport().set_input_as_handled()
	_tracking = true
	_pointer = pointer
	_down_msec = Time.get_ticks_msec()
	_down_pos = pos
	_moved = false
	_button.set_pressed_no_signal(true)
	_timer.start(float(TAP_MS) / 1000.0)


func _on_hold() -> void:
	if _tracking and not is_open():
		if get_tree().has_group(RadialMenu.INPUT_CAPTURE_GROUP):
			close()
		else:
			_show_ring(-1)


func _on_move(pos: Vector2) -> void:
	var delta := pos - _down_pos
	if delta.length() >= DRAG_PX and not _moved:
		_moved = true
		if not is_open():
			_show_ring(-1)
	if is_open():
		_highlight_direction(delta)


func _end(pos: Vector2) -> void:
	if not _tracking:
		return
	get_viewport().set_input_as_handled()
	var elapsed := Time.get_ticks_msec() - _down_msec
	var delta := pos - _down_pos
	if is_open():
		_highlight_direction(delta)
		if _highlight >= 0:
			select(_highlight)
	elif elapsed < TAP_MS and not _moved and delta.length() < DRAG_PX:
		quick_swap()
	close()


func _show_ring(initial: int) -> void:
	_radial.open(_entries, "Hold and drag — release to choose", false, _RING_START)
	_set_highlight(initial)


func _nudge(step: int) -> void:
	_set_highlight(clampi(_highlight + step, Tool.SWORD, Tool.CHOP))


func _highlight_direction(delta: Vector2) -> void:
	if delta.length() < DRAG_PX:
		_set_highlight(-1)
		return
	var index := _radial.option_at_direction(delta)
	_set_highlight(_RING_ORDER[index])


func _set_highlight(tool_id: int) -> void:
	_highlight = tool_id
	_radial.highlight(_RING_ORDER.find(tool_id))


func _refresh_button() -> void:
	if _button == null:
		return
	style_button(_hit, _art)
	_button.tooltip_text = NAMES[tool]


func style_button(hit: float, art: float) -> void:
	_hit = hit
	_art = art
	RoundHudStyle.apply_wheel(_button, tool, hit, art)


func _hud_live() -> bool:
	var layer := get_parent() as CanvasLayer
	return layer != null and layer.visible


func _make_disc(node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	return button


func _ensure_actions() -> void:
	_bind("tool_wheel", KEY_Q)
	_bind("tool_sword", KEY_1)
	_bind("tool_bomb", KEY_2)
	_bind("tool_chop", KEY_3)


func _bind(action: String, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == key:
			return
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	InputMap.action_add_event(action, event)
