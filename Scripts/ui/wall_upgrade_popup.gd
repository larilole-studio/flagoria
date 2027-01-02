extends WorldTooltip

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _selected := Vector2i.MAX
var _level_label: Label
var _cost: RichTextLabel
var _shortage: RichTextLabel
var _upgrade: Button

@onready var _requests: StructureRequests = $"../../World/StructureRequests"
@onready var _interaction: Interaction = $"../../World/Interaction"
@onready var _inventory: Inventory = $"../../Inventory"
@onready var _menu := $"../InGameMenu"


func _ready() -> void:
	super._ready()
	_requests.wall_inspected.connect(_select)
	_interaction.mode_changed.connect(func(_mode: Interaction.Mode) -> void: _select(Vector2i.MAX))
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.custom_minimum_size.x = 100
	add_child(rows)
	var heading := HBoxContainer.new()
	rows.add_child(heading)
	_level_label = Label.new()
	_level_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_level_label)
	add_guide_action(heading, _open_guide)
	_cost = ResourceAmounts.resource_line(11)
	_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rows.add_child(_cost)
	_shortage = ResourceAmounts.resource_line(11)
	_shortage.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_shortage.add_theme_color_override("default_color", SHORTAGE)
	rows.add_child(_shortage)
	_upgrade = Button.new()
	_upgrade.name = "Upgrade"
	_upgrade.focus_mode = Control.FOCUS_NONE
	_upgrade.custom_minimum_size.y = 28
	_upgrade.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_upgrade.pressed.connect(_buy)
	rows.add_child(_upgrade)
	register_action(_upgrade)


func _select(cell: Vector2i) -> void:
	_selected = cell
	if cell == Vector2i.MAX:
		hide()


func _process(_delta: float) -> void:
	if _selected == Vector2i.MAX:
		return
	var state: Dictionary = _interaction.world_map.wall_state(_selected)
	if (
		not _interaction.in_reach(_selected)
		or Interaction.player_dead(_interaction.player)
		or state.get("owner") != multiplayer.get_unique_id()
		or _menu.is_open()
		or HudLayoutVisual.blocks_hud_actions()
		or ($"../BuildingsButton" as Button).button_pressed
		or ($"../ParchmentMap" as Control).visible
	):
		_select(Vector2i.MAX)
		return
	var level: int = state["level"]
	var quote := BuildCosts.wall_run_quote(
		_interaction.world_map, _selected, multiplayer.get_unique_id()
	)
	var cells: Array[Vector2i] = quote["cells"]
	var can_upgrade := not cells.is_empty()
	_level_label.text = "%s Lv %d" % ["Gate" if state["gate"] else "Wall", level]
	if not can_upgrade:
		_level_label.text += " (max)"
	_upgrade.visible = can_upgrade
	_cost.visible = can_upgrade
	_shortage.hide()
	if can_upgrade:
		var price: Vector2i = quote["price"]
		var missing := (price - BuildCosts.balance(_inventory)).max(Vector2i.ZERO)
		_upgrade.text = (
			"Upgrade to Lv %d" % (level + 1)
			if cells.size() == 1 and cells[0] == _selected
			else "Upgrade %d %s" % [cells.size(), "segment" if cells.size() == 1 else "segments"]
		)
		_upgrade.disabled = missing != Vector2i.ZERO
		ResourceAmounts.set_resource_line(_cost, ResourceAmounts.resource_price(price))
		if _upgrade.disabled:
			ResourceAmounts.set_resource_line(
				_shortage, ["Short "] + ResourceAmounts.resource_price(missing)
			)
			_shortage.show()
	show()
	place_at(_interaction.get_canvas_transform() * _interaction.cell_center(_selected))


func _open_guide() -> void:
	var state: Dictionary = _interaction.world_map.wall_state(_selected)
	_menu.open_contextual_guide(&"gate" if state.get("gate", false) else &"wall")


func _buy() -> void:
	if _requests.place(BuildCosts.WALL_UPGRADE, [_selected]):
		_select(Vector2i.MAX)
