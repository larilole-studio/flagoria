class_name TuningPanel
extends PanelContainer

signal close_requested

const TARGET_SIZE := Vector2(24, 20)
const VALUE_SIZE := Vector2(40, 0)
const ROW_BUTTON_STYLE := &"TuningRowButton"
const CHANGED_COLOR := Color("#f1cf87")
const SECTIONS := {
	"Economy":
	[
		Tuning.BUILDING,
		Tuning.MINE,
		Tuning.SAWMILL,
		Tuning.HAND_MINING,
		Tuning.CHOPPING,
		Tuning.TRADER
	],
	"Units and combat":
	[Tuning.BUILDINGS, Tuning.SOLDIERS, Tuning.MOVEMENT, Tuning.BOMB, Tuning.COMMAND],
	"World and visuals": [Tuning.VISUALS],
}

var tuning_sync: TuningSync

var _categories: Dictionary
var _tabs := ButtonGroup.new()
var _sections := ButtonGroup.new()
var _category_tabs: Dictionary[String, Button] = {}
var _selected_category := Tuning.BUILDING
var _values: Dictionary[StringName, Label] = {}
var _resets: Dictionary[StringName, Button] = {}
var _defaults: Dictionary[StringName, float] = {}

@onready var _category_buttons: VBoxContainer = %Categories
@onready var _scroll: ScrollContainer = %Scroll
@onready var _rows: VBoxContainer = %Rows
@onready var _close_button: Button = %Close
@onready var _header: HBoxContainer = %Header
@onready var _confirm_reset: HBoxContainer = %ConfirmReset
@onready var _reset_all: Button = %ResetAll


func _ready() -> void:
	_setup_row_button_style()
	_categories = Tuning.entries_by_category()
	_sections.allow_unpress = true
	for section: String in SECTIONS:
		_add_section(section, SECTIONS[section])
	_close_button.pressed.connect(close_requested.emit)
	_reset_all.pressed.connect(_show_reset_confirmation.bind(true))
	%CancelReset.pressed.connect(_show_reset_confirmation.bind(false))
	%ApplyReset.pressed.connect(_reset_all_values)
	Tuning.events.changed.connect(_refresh_value)


func _setup_row_button_style() -> void:
	var row_theme := theme.duplicate() as Theme
	row_theme.set_type_variation(ROW_BUTTON_STYLE, &"Button")
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var style := get_theme_stylebox(state, &"Button").duplicate() as StyleBox
		style.set_content_margin(SIDE_LEFT, 3.0)
		style.set_content_margin(SIDE_RIGHT, 3.0)
		row_theme.set_stylebox(state, ROW_BUTTON_STYLE, style)
	theme = row_theme


func _add_section(title: String, categories: Array) -> void:
	var header := Button.new()
	header.name = title.replace(" ", "")
	header.custom_minimum_size = TARGET_SIZE
	header.add_theme_font_size_override("font_size", 12)
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.toggle_mode = true
	header.button_group = _sections
	_category_buttons.add_child(header)

	var entries := VBoxContainer.new()
	entries.name = header.name + "Categories"
	entries.add_theme_constant_override("separation", 1)
	_category_buttons.add_child(entries)
	for category: String in categories:
		var tab := Button.new()
		tab.name = category.replace(" ", "")
		tab.text = category
		tab.custom_minimum_size = TARGET_SIZE
		tab.add_theme_font_size_override("font_size", 12)
		tab.toggle_mode = true
		tab.button_group = _tabs
		tab.pressed.connect(_show_category.bind(category))
		entries.add_child(tab)
		_category_tabs[category] = tab
	header.toggled.connect(_set_section.bind(header, entries, title))
	var expanded := categories.has(_selected_category)
	header.set_pressed_no_signal(expanded)
	_set_section(expanded, header, entries, title)


func _set_section(expanded: bool, header: Button, entries: VBoxContainer, title: String) -> void:
	header.text = "%s %s" % ["−" if expanded else "+", title]
	entries.visible = expanded


func open() -> void:
	show()
	_show_reset_confirmation(false)
	_show_category(_selected_category)
	_close_button.grab_focus()


func _show_category(category: String) -> void:
	_selected_category = category
	_category_tabs[category].set_pressed_no_signal(true)
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_values.clear()
	_resets.clear()
	_defaults.clear()
	for entry: Dictionary in _categories[category]:
		_add_row(entry)
	_scroll.scroll_vertical = 0


func _add_row(entry: Dictionary) -> void:
	var key: StringName = entry["key"]
	var row := HBoxContainer.new()
	row.name = String(key).replace(".", "_")
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 3)
	_rows.add_child(row)

	var label := Label.new()
	label.text = entry["label"]
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 12)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(_stepper("Decrease", "−", entry, -1.0))

	var value_label := Label.new()
	value_label.name = "Value"
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.custom_minimum_size = VALUE_SIZE
	value_label.add_theme_font_size_override("font_size", 13)
	row.add_child(value_label)
	_values[key] = value_label
	row.add_child(_stepper("Increase", "+", entry, 1.0))

	# Reserve space so the steppers stay under the finger when Reset appears.
	var reset_slot := HBoxContainer.new()
	reset_slot.name = "ResetSlot"
	reset_slot.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(reset_slot)

	var reset_button := Button.new()
	reset_button.name = "Reset"
	reset_button.text = "Reset"
	reset_button.theme_type_variation = ROW_BUTTON_STYLE
	reset_button.tooltip_text = "Reset to %s" % _value_text(entry["default"])
	reset_button.accessibility_name = "%s (%s)" % [reset_button.tooltip_text, entry["label"]]
	reset_button.custom_minimum_size = TARGET_SIZE
	reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_button.add_theme_font_size_override("font_size", 11)
	reset_button.mouse_filter = Control.MOUSE_FILTER_PASS
	reset_button.pressed.connect(tuning_sync.reset.bind(key))
	reset_slot.add_child(reset_button)
	reset_slot.custom_minimum_size.x = reset_button.get_combined_minimum_size().x
	_resets[key] = reset_button
	_defaults[key] = entry["default"]

	var copy_button := Button.new()
	copy_button.name = "Copy"
	copy_button.text = "Copy"
	copy_button.theme_type_variation = ROW_BUTTON_STYLE
	copy_button.tooltip_text = "Copy key, default, and current value"
	copy_button.accessibility_name = "Copy %s tuning value" % entry["label"]
	copy_button.custom_minimum_size = TARGET_SIZE
	copy_button.add_theme_font_size_override("font_size", 11)
	copy_button.mouse_filter = Control.MOUSE_FILTER_PASS
	copy_button.pressed.connect(_copy_value.bind(key))
	row.add_child(copy_button)
	_refresh_value(key)


func _stepper(action: String, glyph: String, entry: Dictionary, direction: float) -> Button:
	var button := Button.new()
	button.name = action
	button.text = glyph
	button.theme_type_variation = ROW_BUTTON_STYLE
	button.add_theme_font_size_override("font_size", 13)
	button.accessibility_name = "%s %s" % [action, entry["label"]]
	button.custom_minimum_size = TARGET_SIZE
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.pressed.connect(_step_value.bind(entry["key"], direction * float(entry["step"])))
	return button


func _step_value(key: StringName, delta: float) -> void:
	tuning_sync.step_value(key, delta)


func _copy_value(key: StringName) -> void:
	var default_text := _value_text(_defaults[key])
	var current_text := _value_text(Tuning.value(key))
	DisplayServer.clipboard_set("%s (default %s, current %s)" % [key, default_text, current_text])


func _refresh_value(key: StringName) -> void:
	if _values.has(key):
		var value := Tuning.value(key)
		_values[key].text = _value_text(value)
		var changed := not is_equal_approx(value, _defaults[key])
		_resets[key].visible = changed
		if changed:
			_values[key].add_theme_color_override("font_color", CHANGED_COLOR)
		else:
			_values[key].remove_theme_color_override("font_color")


func _show_reset_confirmation(confirm: bool) -> void:
	_header.visible = not confirm
	_confirm_reset.visible = confirm
	if confirm:
		%CancelReset.grab_focus()
	else:
		_reset_all.grab_focus()


func _reset_all_values() -> void:
	tuning_sync.reset_all()
	_show_reset_confirmation(false)


static func _value_text(value: float) -> String:
	return String.num(value, 2).trim_suffix(".0")
