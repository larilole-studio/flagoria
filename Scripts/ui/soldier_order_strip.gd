class_name SoldierOrderStrip
extends Button

var command: SoldierCommand
var _panel: PanelContainer
var _scope: Label
var _all: Button
var _defend: Button
var _focus: Button
var _follow: Button
var _split: Button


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
	_scope = Label.new()
	_scope.name = "Scope"
	_scope.add_theme_font_override("font", RadialMenu.PIXEL_FONT)
	_scope.add_theme_font_size_override("font_size", 9)
	_scope.add_theme_color_override("font_color", RadialMenu.GOLD)
	_scope.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scope_row.add_child(_scope)
	_all = _button(scope_row, "All", "All troops", func(): command.select_all())

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	rows.add_child(actions)
	_defend = _button(actions, "Defend", "Defend", _choose.bind("guard"))
	_focus = _button(actions, "Focus", "Focus attack", _choose.bind("attack"))
	_follow = _button(actions, "Follow", "Follow", _choose.bind("follow"))
	var split_row := HBoxContainer.new()
	split_row.name = "CompanyActions"
	rows.add_child(split_row)
	_split = _button(split_row, "Split", "Split company", _open_split)
	_panel.hide()
	_panel.minimum_size_changed.connect(_panel.reset_size)
	_panel.resized.connect(_place)
	get_viewport().size_changed.connect(_place)
	_place()


func bind_command(next: SoldierCommand) -> void:
	if next == command:
		return
	if is_instance_valid(command):
		command.scope_changed.disconnect(_open)
	command = next
	_panel.hide()
	if is_instance_valid(command):
		command.scope_changed.connect(_open)


func update_orders() -> void:
	visible = is_instance_valid(command) and command.can_open_orders()
	if not visible:
		_close()
		return
	if not _panel.visible:
		return
	var count := command.selected_count()
	var scope := "All troops" if command.all_selected() else "Company"
	_scope.text = "%s · %d" % [scope, count] if count > 0 else "Select troops"
	_all.disabled = command.all_selected()
	for button in [_defend, _focus, _follow]:
		button.disabled = count == 0
	(_split.get_parent() as Control).visible = count > 1 and not command.all_selected()


func toggle() -> void:
	if _panel.visible:
		_close()
	elif visible:
		if command.is_aiming():
			command.cancel_map_order()
		_open()


func _open() -> void:
	if not command.can_open_orders():
		return
	_panel.show()
	command.set_strip_open(true)
	update_orders()


func _close() -> void:
	_panel.hide()
	if is_instance_valid(command):
		command.set_strip_open(false)


func _choose(order: String) -> void:
	command.choose_order(order)
	if command.is_aiming():
		_close()


func _open_split() -> void:
	command.open_split()
	_close()


func _place() -> void:
	var view := get_viewport_rect()
	position = Vector2(view.get_center().x - size.x / 2.0, view.end.y - size.y - 8.0)
	_panel.position = Vector2((size.x - _panel.size.x) / 2.0, -_panel.size.y - 4.0)


func _button(row: HBoxContainer, id: String, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	_style_button(button)
	button.pressed.connect(action)
	row.add_child(button)
	return button


func _style_button(button: Button) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(26, 25)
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
