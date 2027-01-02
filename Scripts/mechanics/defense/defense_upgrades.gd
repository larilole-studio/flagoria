class_name DefenseUpgrades
extends Node
## The host purchases one requested level at a time and publishes the result.
## Saved and join rows carry the same upgrade count and HP.

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _panel: WorldTooltip
var _title: Label
var _stats: Label
var _price: RichTextLabel
var _gain: Label
var _shortage: RichTextLabel
var _refusal: Label
var _button: Button
var _selected_id := -1
var _shown_id := 0
var _shown_upgrade := 0
@onready var _map: TileMap = $"../worldMap"
@onready var _land: LandScore = $"../LandScore"
@onready var _health: BuildingHealth = $"../BuildingHealth"
@onready var _guns: TowerGuns = $"../TowerGuns"
@onready var _inventory: Inventory = $"../../Inventory"
@onready var _menu := $"../../CanvasLayer1/InGameMenu"


func _ready() -> void:
	_panel = WorldTooltip.new()
	_panel.name = "TowerUpgrade"
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.custom_minimum_size.x = 128
	_panel.add_child(rows)
	var heading := HBoxContainer.new()
	rows.add_child(heading)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 13)
	heading.add_child(_title)
	_panel.add_guide_action(heading, _open_guide)
	rows.add_child(HSeparator.new())
	_stats = Label.new()
	_stats.name = "Stats"
	rows.add_child(_stats)
	_price = _resource_row(rows, "Price")
	_gain = Label.new()
	_gain.name = "Gain"
	_gain.add_theme_color_override("font_color", WorldTooltip.ACCENT)
	rows.add_child(_gain)
	_shortage = _resource_row(rows, "Shortage")
	_shortage.add_theme_color_override("default_color", WorldTooltip.SHORTAGE)
	_refusal = Label.new()
	_refusal.add_theme_color_override("font_color", WorldTooltip.SHORTAGE)
	rows.add_child(_refusal)
	_button = Button.new()
	_button.name = "Upgrade"
	_button.text = "Upgrade"
	_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rows.add_child(_button)
	_panel.register_action(_button)
	_panel.hide()
	$"../../CanvasLayer1".add_child.call_deferred(_panel)
	_button.pressed.connect(_request_shown_level)
	_land.defense_tapped.connect(inspect_structure)


static func _resource_row(rows: VBoxContainer, row_name: String) -> RichTextLabel:
	var row := ResourceAmounts.resource_line(10)
	row.name = row_name
	row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rows.add_child(row)
	return row


func _input(event: InputEvent) -> void:
	if not _panel.is_visible_in_tree():
		return
	if not (
		event is InputEventScreenTouch
		or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	):
		return
	# Outside presses also dismiss when a HUD control consumes the event.
	if (
		event.pressed
		and not Rect2(Vector2.ZERO, _panel.size).has_point(
			_panel.get_global_transform_with_canvas().affine_inverse() * event.position
		)
	):
		_selected_id = -1


func inspect_structure(entry: Dictionary) -> void:
	_selected_id = entry["id"] if DefenseStats.TYPES.has(entry["name"]) else -1


func _process(_delta: float) -> void:
	if _menu.is_open() or HudLayoutVisual.blocks_hud_actions():
		_selected_id = -1
		_land.clear_selection()
	var id := _selected_id
	var entry: Dictionary = _map._structures.placement_details(id)
	var kind: String = entry.get("name", "")
	if (
		entry.get("owner") != multiplayer.get_unique_id()
		or not DefenseStats.TYPES.has(kind)
		or _health.hp(id) <= 0
	):
		_panel.hide()
		return
	var current := int(entry.get("upgrade_level", 0))
	var next := current + 1
	if _shown_id != id or _shown_upgrade != next:
		_refusal.text = ""
	_shown_id = id
	_shown_upgrade = next
	var tower: String = ["Tower", "Garrison Watchtower", "Heavy Garrison Watchtower"][
		DefenseStats.tier(current) - 1
	]
	if current == DefenseStats.BALLISTA_LEVEL:
		tower = "Ballista"
	_title.text = "%s  ·  Lv %d" % [tower, next]
	_stats.text = (
		"%d px range  ·  %d max HP" % [_guns.firing_range(kind, current), _health.max_hp(id)]
	)
	var wall_damage := DefenseStats.wall_damage(kind, current)
	_stats.text += (
		"\nSiege defense  ·  %d wall damage" % wall_damage if wall_damage > 0 else "\nAnti-infantry"
	)
	_quote(kind, next)
	_panel.show()
	var at := _map.map_to_local(entry["anchor"]) - Vector2(0, 48)
	_panel.place_at(_map.get_global_transform_with_canvas() * at)


func _open_guide() -> void:
	var entry: Dictionary = _map._structures.placement_details(_shown_id)
	_menu.open_contextual_guide(StringName(entry.get("name", "")))


func _quote(kind: String, next: int) -> void:
	var price := BuildingLevels.price(kind, next)
	var available := price != Vector2i.ZERO
	var short := (price - BuildCosts.balance(_inventory)).max(Vector2i.ZERO)
	_button.text = "Upgrade to Ballista" if next == DefenseStats.BALLISTA_LEVEL else "Upgrade"
	_price.visible = available
	_button.visible = available
	_button.disabled = short != Vector2i.ZERO
	_shortage.visible = available and _button.disabled
	_refusal.visible = available and not _refusal.text.is_empty()
	_gain.text = "Max level"
	if available:
		var before := DefenseStats.for_kind(kind, next - 1)
		var after := DefenseStats.for_kind(kind, next)
		_gain.text = (
			"+%d px  ·  +%d max HP"
			% [after["reach"] - before["reach"], after["health"] - before["health"]]
		)
		var damage_change := int(after["damage"]) - int(before["damage"])
		if damage_change != 0:
			_gain.text += "\n%+d damage to units" % damage_change
		var wall_damage := DefenseStats.wall_damage(kind, next)
		if wall_damage != DefenseStats.wall_damage(kind, next - 1):
			_gain.text += "\nSiege defense  ·  %d wall damage" % wall_damage
		if next > DefenseStats.BALLISTA_LEVEL:
			_gain.text += "\n%.2f s faster reload" % (before["cooldown"] - after["cooldown"])
		_button.accessibility_name = (
			"Upgrade to level %d, %d wood and %d stone" % [next + 1, price.x, price.y]
		)
		ResourceAmounts.set_resource_line(_price, ResourceAmounts.resource_price(price))
	if _shortage.visible:
		ResourceAmounts.set_resource_line(
			_shortage, ["Short "] + ResourceAmounts.resource_price(short)
		)


func _request_shown_level() -> void:
	_refusal.text = ""
	if multiplayer.is_server():
		_refusal.text = _purchase(_shown_id, multiplayer.get_unique_id(), _shown_upgrade)
	else:
		upgrade(_shown_id, _shown_upgrade)


func upgrade(id: int, requested: int) -> bool:
	if multiplayer.is_server():
		return host_upgrade(id, multiplayer.get_unique_id(), requested)
	return rpc_id(1, &"_request_upgrade", id, requested) == OK


func host_upgrade(id: int, peer_id: int, requested: int) -> bool:
	return multiplayer.is_server() and _purchase(id, peer_id, requested).is_empty()


func _purchase(id: int, peer_id: int, requested: int) -> String:
	var entry: Dictionary = _map._structures.placement_details(id)
	var kind: String = entry.get("name", "")
	if (
		peer_id <= 0
		or not DefenseStats.TYPES.has(kind)
		or entry.get("owner") != peer_id
		or _health.hp(id) <= 0
	):
		return "Tower unavailable"
	var current := int(entry.get("upgrade_level", 0))
	var price := BuildingLevels.price(kind, requested)
	if requested != current + 1 or price == Vector2i.ZERO:
		return "Upgrade unavailable"
	var local := peer_id == multiplayer.get_unique_id()
	var funds := BuildCosts.balance(_inventory) if local else _inventory.peer_balance(peer_id)
	if not BuildCosts.shortage(funds, price).is_empty():
		return "Not enough resources"
	if local and not BuildCosts.charge(_inventory, price):
		return "Not enough resources"
	var hp_gain := (
		DefenseStats.health_bonus(kind, requested) - DefenseStats.health_bonus(kind, current)
	)
	var hp := _health.hp(id) + hp_gain
	if not _map._structures.set_upgrade_level(id, requested, hp):
		if local:
			BuildCosts.credit(_inventory, price)
		return "Tower unavailable"
	if not local:
		$"../Interaction".issue_charge(peer_id, price)
	if not multiplayer.get_peers().is_empty():
		_receive_upgrade.rpc(id, requested, hp)
	return ""


@rpc("any_peer", "reliable", "call_remote")
func _request_upgrade(id: int, requested: int) -> void:
	if not ServerRequestBudget.allow_remote(get_parent(), ServerRequestBudget.Action.UPGRADE):
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var reason := _purchase(id, peer_id, requested)
	if not reason.is_empty():
		_receive_refusal.rpc_id(peer_id, id, requested, reason)


@rpc("authority", "reliable", "call_remote")
func _receive_upgrade(id: int, approved: int, hp: int) -> void:
	var entry: Dictionary = _map._structures.placement_details(id)
	if (
		multiplayer.get_remote_sender_id() == 1
		and DefenseStats.TYPES.has(entry.get("name", ""))
		and approved == int(entry.get("upgrade_level", 0)) + 1
	):
		_map._structures.set_upgrade_level(id, approved, hp)


@rpc("authority", "reliable", "call_remote")
func _receive_refusal(id: int, requested: int, reason: String) -> void:
	if multiplayer.get_remote_sender_id() == 1 and id == _shown_id and requested == _shown_upgrade:
		_refusal.text = reason
