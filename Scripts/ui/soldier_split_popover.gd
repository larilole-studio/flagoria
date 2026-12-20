extends WorldTooltip
## Company count picker. SoldierCommand owns the map gesture and submission.

var count := 0
var total := 0

var _total_label: Label
var _count_label: Label
var _less: Button
var _more: Button


func _ready() -> void:
	super._ready()
	add_to_group(&"precise_hud_hit")
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 2)
	add_child(rows)
	var title := Label.new()
	title.text = "Split company"
	title.add_theme_font_size_override("font_size", 10)
	rows.add_child(title)
	_total_label = Label.new()
	_total_label.add_theme_font_size_override("font_size", 8)
	_total_label.add_theme_color_override("font_color", WorldTooltip.ACCENT)
	rows.add_child(_total_label)

	var presets := HBoxContainer.new()
	presets.name = "Presets"
	rows.add_child(presets)
	_button(presets, "Half", "Half", func() -> void: _select(floori(total / 2.0)))
	_button(presets, "Five", "5", func() -> void: _select(5))
	_button(presets, "All", "All", func() -> void: _select(total))

	var stepper := HBoxContainer.new()
	stepper.name = "Stepper"
	rows.add_child(stepper)
	_less = _button(stepper, "Less", "−", func() -> void: _select(count - 1))
	_less.accessibility_name = "Send one fewer soldier"
	_count_label = Label.new()
	_count_label.name = "Count"
	_count_label.add_theme_font_size_override("font_size", 8)
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stepper.add_child(_count_label)
	_more = _button(stepper, "More", "+", func() -> void: _select(count + 1))
	_more.accessibility_name = "Send one more soldier"


func present(members: int) -> void:
	total = members
	_total_label.text = "%d soldiers" % total
	_select(floori(total / 2.0))
	show()


func _select(value: int) -> void:
	count = clampi(value, 1, total)
	_count_label.text = "Send %d of %d" % [count, total]
	_less.disabled = count == 1
	_more.disabled = count == total


func _button(row: HBoxContainer, node_name: String, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(22, 22)
	button.add_theme_font_size_override("font_size", 9)
	button.pressed.connect(action)
	row.add_child(button)
	register_action(button)
	return button
