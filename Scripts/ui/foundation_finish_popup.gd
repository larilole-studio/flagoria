extends Node
## Present the finish action at the foundation's claim flag.

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _selected := 0
var _anchor := Vector2i.ZERO
var _panel: WorldTooltip
var _hint: Label
var _cost: RichTextLabel
var _shortage: RichTextLabel
var _finish: Button
var _refusal := ""

@onready var _map: TileMap = $"../../World/worldMap"
@onready var _interaction: Interaction = $"../../World/Interaction"
@onready var _inventory: Inventory = $"../../Inventory"
@onready var _requests: FoundationRequests = $"../../World/FoundationRequests"
@onready var _menu := $"../InGameMenu"


func _ready() -> void:
	_panel = WorldTooltip.new()
	_panel.name = "FoundationFinish"
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	_panel.add_child(rows)
	var heading := HBoxContainer.new()
	rows.add_child(heading)
	var title := Label.new()
	title.text = "Castle foundation"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 13)
	heading.add_child(title)
	_panel.add_guide_action(heading, _menu.open_contextual_guide.bind(BuildCosts.CASTLE_FOUNDATION))
	_hint = Label.new()
	_hint.name = "Hint"
	rows.add_child(_hint)
	_cost = ResourceAmounts.resource_line(10)
	_cost.name = "Cost"
	rows.add_child(_cost)
	ResourceAmounts.set_resource_line(
		_cost, ResourceAmounts.resource_price(BuildCosts.FINISH_CASTLE_PRICE)
	)
	_shortage = ResourceAmounts.resource_line(10)
	_shortage.name = "Shortage"
	_shortage.add_theme_color_override("default_color", WorldTooltip.SHORTAGE)
	rows.add_child(_shortage)
	_finish = Button.new()
	_finish.name = "Finish"
	_finish.text = "Finish castle"
	_finish.accessibility_name = (
		"Finish castle, %d wood and %d stone"
		% [BuildCosts.FINISH_CASTLE_PRICE.x, BuildCosts.FINISH_CASTLE_PRICE.y]
	)
	_finish.pressed.connect(_request_finish)
	rows.add_child(_finish)
	_panel.register_action(_finish)
	_requests.foundation_refused.connect(_show_refusal)
	_panel.hide()
	get_parent().add_child.call_deferred(_panel)


func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(_interaction.player):
		return
	if event is InputEventScreenTouch and not event.pressed and not event.canceled:
		if _interaction.touch_on_hud(event.position):
			return
		var cell := _map.local_to_map(_map.to_local(_interaction.to_world(event.position)))
		var entry: Dictionary = _map.structure_placement_at(cell)
		_selected = entry.get("id", 0) if entry.get("name") == BuildCosts.CASTLE_FOUNDATION else 0
		_anchor = entry.get("anchor", cell)
		_refusal = ""


func _process(_delta: float) -> void:
	if _selected == 0 or _menu.is_open() or HudLayoutVisual.blocks_hud_actions():
		_panel.hide()
		return
	var entry: Dictionary = _map.structure_placement_at(_anchor)
	if entry.get("id") != _selected or entry.get("name") != BuildCosts.CASTLE_FOUNDATION:
		_selected = 0
		_panel.hide()
		return
	var flag := _anchor
	if not _interaction.in_reach(flag) or Interaction.player_dead(_interaction.player):
		_panel.hide()
		return
	var owned: bool = entry.owner == multiplayer.get_unique_id()
	var short := (BuildCosts.FINISH_CASTLE_PRICE - BuildCosts.balance(_inventory)).max(
		Vector2i.ZERO
	)
	_hint.text = _refusal if owned else "Stand by the flag to claim"
	_hint.visible = not _hint.text.is_empty()
	_cost.visible = owned
	_finish.visible = owned
	_finish.disabled = short != Vector2i.ZERO
	_shortage.visible = owned and _finish.disabled
	if _shortage.visible:
		ResourceAmounts.set_resource_line(
			_shortage, ["Short "] + ResourceAmounts.resource_price(short)
		)
	_panel.show()
	var target := _map.get_global_transform_with_canvas() * _map.map_to_local(flag)
	_panel.place_at(target)


func _request_finish() -> void:
	_refusal = ""
	_requests.finish_foundation(_anchor)


func _show_refusal(anchor: Vector2i, reason: String) -> void:
	if _selected != 0 and anchor == _anchor:
		_refusal = reason
