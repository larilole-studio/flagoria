class_name SoldierOrderStrip
extends Button

const CONTROL_GAP := 6.0

var command: SoldierCommand
var _panel: PanelContainer
var _scope: Label
var _previous: Button
var _next: Button
var _defend: Button
var _focus: Button
var _follow: Button
var _actions: HBoxContainer
var _split: Button
var _stepper: HBoxContainer
var _count: Label
var _less: Button
var _more: Button
var _detach_count := 0
var _detach_total := 0
var _detach_source := ""
var _detach_limit := 0


func _ready() -> void:
	text = "Orders"
	accessibility_name = "Soldier orders"
	tooltip_text = "Soldier orders (4)"
	_style_button(self)
	pressed.connect(toggle)
	_panel = PanelContainer.new()
	_panel.name = "Strip"
	_panel.add_theme_stylebox_override("panel", _frame(RadialMenu.INK, RadialMenu.SAGE))
	add_child(_panel)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	_panel.add_child(rows)

	var scope_row := HBoxContainer.new()
	scope_row.name = "ScopeRow"
	rows.add_child(scope_row)
	_previous = _button(scope_row, "Previous", "<", func(): command.cycle_selection(-1))
	_previous.accessibility_name = "Previous troop scope"
	_scope = Label.new()
	_scope.name = "Scope"
	_scope.add_theme_font_override("font", RadialMenu.PIXEL_FONT)
	_scope.add_theme_font_size_override("font_size", 9)
	_scope.add_theme_color_override("font_color", RadialMenu.GOLD)
	_scope.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scope.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scope.custom_minimum_size.x = 94
	scope_row.add_child(_scope)
	_next = _button(scope_row, "Next", ">", func(): command.cycle_selection(1))
	_next.accessibility_name = "Next troop scope"
	_button(scope_row, "All", "All", func(): command.select_all()).accessibility_name = "All troops"

	_actions = HBoxContainer.new()
	_actions.name = "Actions"
	rows.add_child(_actions)
	_defend = _button(_actions, "Defend", "Defend", _choose.bind("guard"))
	_focus = _button(_actions, "Focus", "Focus", _choose.bind("attack"))
	_focus.accessibility_name = "Focus attack"
	_follow = _button(_actions, "Follow", "Follow", _choose.bind("follow"))
	_split = _button(_actions, "Split", "Split", _set_half)
	for button in [_defend, _focus, _follow, _split]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_stepper = HBoxContainer.new()
	_stepper.name = "DetachCount"
	_stepper.add_theme_constant_override("separation", 3)
	rows.add_child(_stepper)
	_less = _button(_stepper, "Less", "−", _change_count.bind(-1))
	_less.accessibility_name = "Detach one fewer"
	_count = Label.new()
	_count.name = "Count"
	_count.add_theme_font_override("font", RadialMenu.PIXEL_FONT)
	_count.add_theme_font_size_override("font_size", 9)
	_count.add_theme_color_override("font_color", RadialMenu.GOLD)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stepper.add_child(_count)
	_more = _button(_stepper, "More", "+", _change_count.bind(1))
	_more.accessibility_name = "Detach one more"
	_button(_stepper, "Half", "Half", _set_half)
	_button(_stepper, "Aim", "Send", _aim_detachment)
	_button(_stepper, "Cancel", "Cancel", _cancel_split)
	_panel.hide()
	_panel.minimum_size_changed.connect(_panel.reset_size)
	_panel.resized.connect(_place)
	get_viewport().size_changed.connect(_place)
	_place()


func bind_command(next: SoldierCommand) -> void:
	if next == command:
		return
	if is_instance_valid(command):
		command.scope_changed.disconnect(_scope_changed)
	command = next
	_panel.hide()
	if is_instance_valid(command):
		command.scope_changed.connect(_scope_changed)


func update_orders() -> void:
	visible = is_instance_valid(command) and command.can_open_orders()
	if not visible:
		_close()
		return
	if not _panel.visible:
		return
	var count := command.selected_count()
	var names := command.formation_names()
	var selected := command.selected_names()
	if command.all_selected():
		_scope.text = "All troops · %d" % count
	elif selected.is_empty():
		_scope.text = "Select troops"
	else:
		_scope.text = "Squad %d · %d" % [names.find(selected[0]) + 1, count]
	_previous.disabled = names.is_empty()
	_next.disabled = names.is_empty()
	for button in [_defend, _focus, _follow]:
		button.disabled = count == 0

	var source := command.split_source()
	var source_name := str(source.name) if source != null else ""
	var available := source.member_count() if source != null else 0
	# All can send one whole soldier when no formation has multiple members.
	var limit := maxi(1, available - 1) if count > 1 else 0
	if _detach_source != source_name or _detach_total != available or _detach_limit != limit:
		_detach_count = 0
	_detach_source = source_name
	_detach_total = available
	_detach_limit = limit
	_split.disabled = limit == 0
	_stepper.visible = _detach_count > 0
	_actions.visible = not _stepper.visible
	if _stepper.visible:
		_scope.text = "From squad %d" % [names.find(source_name) + 1]
		_count.text = "%d/%d" % [_detach_count, _detach_total]
		_less.disabled = _detach_count <= 1
		_more.disabled = _detach_count >= _detach_limit


func toggle() -> void:
	if _panel.visible:
		_close()
	elif visible:
		if command.is_aiming():
			command.cancel_map_order()
		_open()


func _scope_changed() -> void:
	_detach_count = 0
	_open()


func _open() -> void:
	if not command.can_open_orders():
		return
	_panel.show()
	_place()
	command.set_strip_open(true)
	update_orders()


func _close() -> void:
	_detach_count = 0
	_panel.hide()
	if is_instance_valid(command):
		command.set_strip_open(false)


func _choose(order: String) -> void:
	command.choose_order(order)
	if command.is_aiming():
		_close()


func _set_half() -> void:
	_detach_count = maxi(1, floori(_detach_total / 2.0))
	update_orders()


func _cancel_split() -> void:
	_detach_count = 0
	update_orders()


func _change_count(delta: int) -> void:
	_detach_count = clampi(_detach_count + delta, 1, _detach_limit)
	update_orders()


func _aim_detachment() -> void:
	command.detach_to_defend(_detach_count, _detach_total)
	if command.is_aiming():
		_close()


func _place() -> void:
	var view := get_viewport_rect()
	position = Vector2(view.get_center().x - size.x / 2.0, view.end.y - size.y - 8.0)
	var right := view.end.x
	var left := view.position.x
	var above := position.y
	var hud := get_parent() as CanvasLayer
	var layout := get_node("/root/HudLayout")
	var top := position.y - _panel.size.y - 4.0
	for id in ["joystick", "run", "wheel", "attack"]:
		var bounds: Rect2 = layout.control_hit_rect(id, hud)
		if not bounds.has_area() or bounds.end.y <= top or bounds.position.y >= position.y:
			continue
		above = minf(above, bounds.position.y)
		if id == "joystick":
			left = maxf(left, bounds.end.x + CONTROL_GAP)
		else:
			right = minf(right, bounds.position.x - CONTROL_GAP)
	var x := view.get_center().x - _panel.size.x / 2.0
	if _panel.size.x <= right - left:
		x = clampf(x, left, right - _panel.size.x)
	else:
		top = maxf(view.position.y, above - _panel.size.y - CONTROL_GAP)
	_panel.position = Vector2(x, top) - position


func _button(row: HBoxContainer, id: String, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	_style_button(button)
	if row == _stepper:
		button.custom_minimum_size.x = 32
	button.pressed.connect(action)
	row.add_child(button)
	return button


func _style_button(button: Button) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(34, 28)
	button.add_theme_font_override("font", RadialMenu.PIXEL_FONT)
	button.add_theme_font_size_override("font_size", 9)
	button.add_theme_color_override("font_color", RadialMenu.GOLD)
	button.add_theme_stylebox_override("normal", _frame(RadialMenu.FACE, RadialMenu.SAGE))
	button.add_theme_stylebox_override("hover", _frame(RadialMenu.FACE, RadialMenu.GOLD))
	button.add_theme_stylebox_override("pressed", _frame(RadialMenu.SELECTED_FACE, RadialMenu.GOLD))
	button.add_theme_stylebox_override("disabled", _frame(RadialMenu.INK, RadialMenu.SAGE))


func _frame(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 4)
	return style
