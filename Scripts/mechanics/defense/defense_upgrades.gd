class_name DefenseUpgrades
extends Node
## One upgrade to an owned tower. The host validates the purchase and
## publishes the new placement state. Saved and join rows carry that state.

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")
const PRICE: Vector2i = DefenseStats.UPGRADE["cost"]

var _button: Button
var _price_line: RichTextLabel
@onready var _map: TileMap = $"../worldMap"
@onready var _land: LandScore = $"../LandScore"
@onready var _health: BuildingHealth = $"../BuildingHealth"
@onready var _inventory: Inventory = $"../../Inventory"


func _ready() -> void:
	_button = Button.new()
	_button.name = "TowerUpgrade"
	_button.accessibility_name = "Upgrade, %d wood and %d stone" % [PRICE.x, PRICE.y]
	_button.theme = preload("res://art/ui/main_menu_theme.tres")
	_price_line = ResourceAmounts.resource_button_line(_button)
	ResourceAmounts.set_resource_line(
		_price_line, ["Upgrade · "] + ResourceAmounts.resource_price(PRICE)
	)
	_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_button.offset_left = -100
	_button.offset_right = 100
	_button.offset_top = 32
	_button.offset_bottom = 58
	_button.hide()
	$"../../CanvasLayer1".add_child.call_deferred(_button)
	_button.pressed.connect(func() -> void: upgrade(_land.selected_tower))


func _process(_delta: float) -> void:
	var id := _land.selected_tower
	var eligible := can_upgrade(id, multiplayer.get_unique_id())
	_button.visible = eligible and not HudLayoutVisual.blocks_hud_actions()
	_button.disabled = not BuildCosts.shortage(BuildCosts.balance(_inventory), PRICE).is_empty()
	_price_line.modulate.a = 0.55 if _button.disabled else 1.0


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
