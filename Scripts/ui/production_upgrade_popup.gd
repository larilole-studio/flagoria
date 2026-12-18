extends Node
## Local purchase presentation for production buildings.

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _selected := 0
var _panel: WorldTooltip
var _title: Label
var _level: Label
var _info: RichTextLabel
var _next: RichTextLabel
var _shortage: RichTextLabel
var _upgrade: Button

@onready var _map: TileMap = $"../../World/worldMap"
@onready var _interaction: Interaction = $"../../World/Interaction"
@onready var _inventory: Inventory = $"../../Inventory"
@onready var _requests := $"../../World/ProductionUpgrades"
@onready var _menu := $"../InGameMenu"


func _ready() -> void:
	_panel = WorldTooltip.new()
	_panel.name = "ProductionLevel"
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.custom_minimum_size.x = 116
	_panel.add_child(rows)
	var heading := HBoxContainer.new()
	heading.name = "Heading"
	rows.add_child(heading)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 13)
	heading.add_child(_title)
	_level = Label.new()
	_level.name = "Level"
	_level.add_theme_color_override("font_color", WorldTooltip.ACCENT)
	heading.add_child(_level)
	rows.add_child(HSeparator.new())
	_info = _resource_row(rows, "Rate")
	_next = _resource_row(rows, "Quote")
	_shortage = _resource_row(rows, "Shortage")
	_shortage.add_theme_color_override("default_color", WorldTooltip.SHORTAGE)
	_upgrade = Button.new()
	_upgrade.name = "Upgrade"
	_upgrade.text = "Upgrade"
	_upgrade.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_upgrade.pressed.connect(_request_selected)
	rows.add_child(_upgrade)
	_panel.register_action(_upgrade)
	_panel.hide()
	get_parent().add_child.call_deferred(_panel)


static func _resource_row(rows: VBoxContainer, row_name: String) -> RichTextLabel:
	var row := ResourceAmounts.resource_line(10)
	row.name = row_name
	row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rows.add_child(row)
	return row


func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(_interaction.player):
		return
	if event is InputEventScreenTouch and not event.pressed and not event.canceled:
		if _interaction.touch_on_hud(event.position):
			return
		var anchor := _map.local_to_map(_map.to_local(_interaction.to_world(event.position)))
		var entry: Dictionary = _map.structure_placement_at(anchor)
		_selected = int(entry.get("id", 0)) if BuildingLevels.supports(entry.get("name", "")) else 0


func _process(_delta: float) -> void:
	if _selected <= 0:
		_panel.hide()
		return
	var entry: Dictionary = _requests.placement(_selected)
	var kind := str(entry.get("name", ""))
	var peer_id := multiplayer.get_unique_id()
	if not BuildingLevels.supports(kind) or not _requests.within_reach(entry, peer_id):
		_panel.hide()
		return
	var upgrade := int(entry.get("upgrade_level", 0))
	var price := BuildingLevels.price(kind, upgrade + 1)
	var sticker := "stone" if kind == "mine" else "log"
	var rate := BuildingLevels.per_minute(kind, upgrade)
	_title.text = kind.capitalize()
	_level.text = "Lv %d" % (upgrade + 1)
	var rate_parts := _rate(sticker, rate)
	_upgrade.visible = entry["owner"] == peer_id and price != Vector2i.ZERO
	_next.visible = price != Vector2i.ZERO
	var funds := BuildCosts.balance(_inventory)
	var short := (price - funds).max(Vector2i.ZERO)
	_upgrade.disabled = short != Vector2i.ZERO
	_shortage.visible = _upgrade.visible and _upgrade.disabled
	if _next.visible:
		var gain := BuildingLevels.per_minute(kind, upgrade + 1) - rate
		rate_parts.append_array(["   "] + _rate(sticker, gain, "+"))
		ResourceAmounts.set_resource_line(_next, ResourceAmounts.resource_price(price))
	if _shortage.visible:
		ResourceAmounts.set_resource_line(
			_shortage, ["Short "] + ResourceAmounts.resource_price(short)
		)
	ResourceAmounts.set_resource_line(_info, rate_parts)
	_panel.visible = not _menu.is_open() and not HudLayoutVisual.blocks_hud_actions()
	if _panel.visible:
		var target := _map.get_global_transform_with_canvas() * _map.map_to_local(entry["anchor"])
		_panel.place_at(target)


static func _rate(sticker: String, per_minute: float, prefix := "") -> Array:
	var digits := ("%.1f" % per_minute).trim_suffix(".0")
	return ResourceAmounts.resource_amount(sticker, "%s%s/min" % [prefix, digits])


func _request_selected() -> void:
	_requests.upgrade(_selected)
