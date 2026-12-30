extends HBoxContainer
## The same editor is used for Worlds and Multiplayer. The host resolves the final choice.

signal choice_changed(choice: Dictionary)


class ClothPreview:
	extends Control
	var cloth := Color.WHITE
	var ink := Color.BLACK
	var mask := 0

	func _draw() -> void:
		var pixel := floorf(minf(size.x, size.y) / (PlayerAppearance.GRID_SIZE + 2))
		var extent := Vector2.ONE * pixel * (PlayerAppearance.GRID_SIZE + 2)
		var at := ((size - extent) / 2.0).floor()
		draw_rect(Rect2(at, extent), cloth.darkened(0.35))
		draw_rect(Rect2(at + Vector2.ONE * pixel, extent - Vector2.ONE * pixel * 2.0), cloth)
		for y in PlayerAppearance.GRID_SIZE:
			for x in PlayerAppearance.GRID_SIZE:
				if mask & (1 << (y * PlayerAppearance.GRID_SIZE + x)):
					var point := at + Vector2(x + 1, y + 1) * pixel
					draw_rect(Rect2(point, Vector2.ONE * pixel), ink)


var _color := 0
var _emblem := 0
var _custom := 0
var _swatch := ClothPreview.new()
var _preview := ClothPreview.new()
var _editor := ColorRect.new()
var _open := Button.new()
var _grid := GridContainer.new()
var _fill := StyleBoxFlat.new()
var _blank := StyleBoxFlat.new()


func _init(owner := 1) -> void:
	_color = PlayerAppearance.COLORS.find(PlayerAppearance.fallback(owner)["color"])
	name = "AppearancePicker"
	_editor.name = "WorldAppearanceEditor" if owner == 1 else "JoinAppearanceEditor"


func _ready() -> void:
	_swatch.custom_minimum_size = Vector2(32, 32)
	add_child(_swatch)
	_open.name = "Appearance"
	_open.text = "Appearance"
	_open.tooltip_text = "Edit your player profile appearance."
	_open.pressed.connect(_show_editor)
	add_child(_open)
	_build_popup()
	_update_preview()


func choice() -> Dictionary:
	var emblem: String = (
		PlayerAppearance.custom_emblem(_custom)
		if _emblem == PlayerAppearance.EMBLEMS.size()
		else PlayerAppearance.EMBLEMS[_emblem]
	)
	return {"color": PlayerAppearance.COLORS[_color], "emblem": emblem}


func apply_choice(value: Dictionary) -> void:
	if value == choice():
		return
	_color_button(_color).set_pressed_no_signal(false)
	_emblem_button(_emblem).set_pressed_no_signal(false)
	_color = PlayerAppearance.COLORS.find(value["color"])
	_emblem = PlayerAppearance.EMBLEMS.find(value["emblem"])
	var custom := _emblem == -1
	_custom = PlayerAppearance.emblem_mask(value["emblem"]) if custom else 0
	if custom:
		_emblem = PlayerAppearance.EMBLEMS.size()
	_color_button(_color).set_pressed_no_signal(true)
	_emblem_button(_emblem).set_pressed_no_signal(true)
	_grid.visible = custom
	for index in _grid.get_child_count():
		(_grid.get_child(index) as Button).set_pressed_no_signal((_custom & (1 << index)) != 0)
	_update_preview()


func _color_button(index: int) -> Button:
	var label: String = PlayerAppearance.COLORS[index]
	return _editor.find_child("Color" + label.capitalize(), true, false) as Button


func _emblem_button(index: int) -> Button:
	var label: String = (
		"custom" if index == PlayerAppearance.EMBLEMS.size() else PlayerAppearance.EMBLEMS[index]
	)
	return _editor.find_child("Emblem" + label.capitalize(), true, false) as Button


func _build_popup() -> void:
	_editor.color = Color(0.08, 0.06, 0.10, 0.75)
	_editor.hide()
	_editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_node("/root/Flagoria/CanvasLayer2").call_deferred("add_child", _editor)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_editor.add_child(center)
	var panel := PanelContainer.new()
	panel.theme = preload("res://art/ui/main_menu_theme.tres")
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	margin.add_child(layout)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	layout.add_child(body)
	var rows := VBoxContainer.new()
	body.add_child(rows)
	_preview.custom_minimum_size = Vector2(60, 60)
	rows.add_child(_preview)
	_add_choices(rows, "Color", PlayerAppearance.COLORS, _color, 4, _select_color)
	var emblems := PlayerAppearance.EMBLEMS + ["custom"]
	_add_choices(rows, "Emblem", emblems, _emblem, 3, _select_emblem)
	_grid.name = "PixelGrid"
	_grid.columns = PlayerAppearance.GRID_SIZE
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_grid.hide()
	body.add_child(_grid)
	for index in PlayerAppearance.GRID_SIZE * PlayerAppearance.GRID_SIZE:
		var pixel := Button.new()
		pixel.name = "Pixel%d" % index
		pixel.custom_minimum_size = Vector2(20, 20)
		pixel.toggle_mode = true
		pixel.tooltip_text = (
			"Row %d, column %d"
			% [
				floori(float(index) / PlayerAppearance.GRID_SIZE) + 1,
				index % PlayerAppearance.GRID_SIZE + 1,
			]
		)
		pixel.add_theme_stylebox_override("normal", _blank)
		pixel.add_theme_stylebox_override("pressed", _fill)
		pixel.add_theme_stylebox_override("hover_pressed", _fill)
		pixel.toggled.connect(_toggle_pixel.bind(index))
		_grid.add_child(pixel)
	var done := Button.new()
	done.name = "Done"
	done.text = "Done"
	done.pressed.connect(_hide_editor)
	layout.add_child(done)


static func _add_choices(
	rows: VBoxContainer,
	title: String,
	choices: Array,
	selected: int,
	columns: int,
	select_option: Callable
) -> void:
	var label := Label.new()
	label.text = title
	rows.add_child(label)
	var grid := GridContainer.new()
	grid.columns = columns
	rows.add_child(grid)
	var group := ButtonGroup.new()
	for index in choices.size():
		var button := Button.new()
		button.text = choices[index].capitalize()
		button.name = title + button.text
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = index == selected
		button.add_theme_font_size_override("font_size", 12)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(select_option.bind(index))
		grid.add_child(button)


func _select_color(index: int) -> void:
	_color = index
	_update_preview()
	choice_changed.emit(choice())


func _select_emblem(index: int) -> void:
	_emblem = index
	_grid.visible = index == PlayerAppearance.EMBLEMS.size()
	_update_preview()
	choice_changed.emit(choice())


func _show_editor() -> void:
	_editor.show()
	(
		_editor
		. find_child("Color" + PlayerAppearance.COLORS[_color].capitalize(), true, false)
		. grab_focus()
	)


func _hide_editor() -> void:
	_editor.hide()
	_open.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if _editor.visible and event.is_action_pressed("ui_cancel"):
		_hide_editor()
		get_viewport().set_input_as_handled()


func _toggle_pixel(enabled: bool, index: int) -> void:
	var bit := 1 << index
	_custom = (_custom | bit) if enabled else (_custom & ~bit)
	_update_preview()
	choice_changed.emit(choice())


func _update_preview() -> void:
	var selected := choice()
	var ramp := PlayerAppearance.cloth(selected["color"])
	var cloth: Color = ramp[1]
	var ink := (
		Color("#252031") if cloth.srgb_to_linear().get_luminance() > 0.30 else Color("#fff5db")
	)
	_fill.bg_color = ink
	_blank.bg_color = cloth
	for preview in [_swatch, _preview]:
		preview.cloth = cloth
		preview.ink = ink
		preview.mask = PlayerAppearance.emblem_mask(selected["emblem"])
		preview.queue_redraw()
