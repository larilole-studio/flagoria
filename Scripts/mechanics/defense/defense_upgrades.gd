class_name DefenseUpgrades
extends Node
## One upgrade to an owned tower. The host validates the purchase and
## publishes the new placement state. Saved and join rows carry that state.

const PRICE: Vector2i = DefenseStats.UPGRADE["cost"]
const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _panel: WorldTooltip
var _title: Label
var _shortage: RichTextLabel
var _button: Button
@onready var _map: TileMap = $"../worldMap"
@onready var _land: LandScore = $"../LandScore"
@onready var _health: BuildingHealth = $"../BuildingHealth"
@onready var _inventory: Inventory = $"../../Inventory"
@onready var _menu = $"../../CanvasLayer1/InGameMenu"


func _ready() -> void:
	_panel = WorldTooltip.new()
	_panel.name = "TowerUpgrade"
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.custom_minimum_size.x = 108
	_panel.add_child(rows)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 13)
	rows.add_child(_title)
	rows.add_child(HSeparator.new())
	var price := _resource_row(rows, "Price")
	ResourceAmounts.set_resource_line(price, ResourceAmounts.resource_price(PRICE))
	var gain := Label.new()
	gain.text = "+%d max health" % DefenseStats.UPGRADE["health"]
	gain.add_theme_color_override("font_color", WorldTooltip.ACCENT)
	rows.add_child(gain)
	_shortage = _resource_row(rows, "Shortage")
	_shortage.add_theme_color_override("default_color", WorldTooltip.SHORTAGE)
	_button = Button.new()
	_button.name = "Upgrade"
	_button.text = "Upgrade"
	_button.accessibility_name = "Upgrade, %d wood and %d stone" % [PRICE.x, PRICE.y]
	_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rows.add_child(_button)
	_panel.register_action(_button)
	_panel.hide()
	$"../../CanvasLayer1".add_child.call_deferred(_panel)
	_button.pressed.connect(func() -> void: upgrade(_land.selected_tower))


static func _resource_row(rows: VBoxContainer, row_name: String) -> RichTextLabel:
	var row := ResourceAmounts.resource_line(10)
	row.name = row_name
	row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rows.add_child(row)
	return row


func _process(_delta: float) -> void:
	var id := _land.selected_tower
	if (
		_menu.is_open()
		or HudLayoutVisual.blocks_hud_actions()
		or not can_upgrade(id, multiplayer.get_unique_id())
	):
		_panel.hide()
		return
	var entry: Dictionary = _map._structures.placement_details(id)
	_title.text = "Ballista" if entry["name"] == DefenseStats.BALLISTA else "Tower"
	var short := (PRICE - BuildCosts.balance(_inventory)).max(Vector2i.ZERO)
	_button.disabled = short != Vector2i.ZERO
	_shortage.visible = _button.disabled
	if _shortage.visible:
		ResourceAmounts.set_resource_line(
			_shortage, ["Short "] + ResourceAmounts.resource_price(short)
		)
	_panel.show()
	var target := _map.get_global_transform_with_canvas() * _map.map_to_local(entry["anchor"])
	_panel.place_at(target)


func can_upgrade(id: int, peer_id: int) -> bool:
	if id <= 0 or peer_id <= 0:
		return false
	var entry: Dictionary = _map._structures.placement_details(id)
	return (
		entry.get("owner") == peer_id
		and DefenseStats.TYPES.has(entry.get("name", ""))
		and entry.get("upgrade_level", 0) == 0
		and _health.hp(id) > 0
	)


func upgrade(id: int) -> bool:
	if multiplayer.is_server():
		return host_upgrade(id, multiplayer.get_unique_id())
	var reported := BuildCosts.balance(_inventory) + _inventory.processed_charges
	return rpc_id(1, &"_request_upgrade", id, reported) == OK


func host_upgrade(id: int, peer_id: int, reported := Vector2i.ZERO) -> bool:
	if not multiplayer.is_server() or not can_upgrade(id, peer_id):
		return false
	var local := peer_id == multiplayer.get_unique_id()
	if local:
		if not BuildCosts.charge(_inventory, PRICE):
			return false
	else:
		var charged := _inventory.issued_charges(peer_id)
		if not BuildCosts.shortage(reported.max(charged) - charged, PRICE).is_empty():
			return false
	var hp := _health.hp(id) + int(DefenseStats.UPGRADE["health"])
	if not _map._structures.set_upgrade_level(id, 1, hp):
		if local:
			BuildCosts.credit(_inventory, PRICE)
		return false
	if not local:
		$"../Interaction".issue_charge(peer_id, PRICE)
	if not multiplayer.get_peers().is_empty():
		_receive_upgrade.rpc(id, hp)
	return true


@rpc("any_peer", "reliable", "call_remote")
func _request_upgrade(id: int, reported: Vector2i) -> void:
	host_upgrade(id, multiplayer.get_remote_sender_id(), reported)


@rpc("authority", "reliable", "call_remote")
func _receive_upgrade(id: int, hp: int) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		_map._structures.set_upgrade_level(id, 1, hp)
