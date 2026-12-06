extends Node
## A producer's building menu requests a single upgrade. The host owns the
## level, validates access and funds, and broadcasts the updated placement.

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _selected := 0
var _panel: PanelContainer
var _info: RichTextLabel
var _next: RichTextLabel
var _upgrade: Button

@onready var _map: TileMap = $"../worldMap"
@onready var _interaction: Interaction = $"../Interaction"
@onready var _inventory: Inventory = $"../../Inventory"
@onready var _health: BuildingHealth = $"../BuildingHealth"


func _ready() -> void:
	_panel = PanelContainer.new()
	_panel.name = "ProductionLevel"
	_panel.theme = preload("res://art/ui/main_menu_theme.tres")
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_left = -106
	_panel.offset_right = 106
	_panel.offset_top = 34
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	_panel.add_child(rows)
	_info = ResourceAmounts.resource_line(8)
	_info.name = "Rate"
	rows.add_child(_info)
	_next = ResourceAmounts.resource_line(10)
	_next.name = "Quote"
	rows.add_child(_next)
	_upgrade = Button.new()
	_upgrade.name = "Upgrade"
	_upgrade.text = "Upgrade"
	_upgrade.add_theme_font_size_override("font_size", 14)
	_upgrade.pressed.connect(_request_selected)
	rows.add_child(_upgrade)
	_panel.hide()
	$"../../CanvasLayer1".add_child.call_deferred(_panel)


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
	var entry: Dictionary = _map._structures.placement_details(_selected)
	var kind := str(entry.get("name", ""))
	var peer_id := multiplayer.get_unique_id()
	if not BuildingLevels.supports(kind) or not _within_reach(entry, peer_id):
		_panel.hide()
		return
	var upgrade := int(entry.get("upgrade_level", 0))
	var price := BuildingLevels.price(kind, upgrade + 1)
	var sticker := "stone" if kind == "mine" else "log"
	var rate := BuildingLevels.per_minute(kind, upgrade)
	ResourceAmounts.set_resource_line(
		_info, ["%s · Lv %d · " % [kind.capitalize(), upgrade + 1]] + _rate(sticker, rate)
	)
	_upgrade.visible = entry["owner"] == peer_id and price != Vector2i.ZERO
	_next.visible = price != Vector2i.ZERO
	_upgrade.disabled = not BuildCosts.shortage(BuildCosts.balance(_inventory), price).is_empty()
	if _next.visible:
		var gain := (
			BuildingLevels.per_minute(kind, upgrade + 1) - BuildingLevels.per_minute(kind, upgrade)
		)
		ResourceAmounts.set_resource_line(
			_next, ResourceAmounts.resource_price(price) + [" · "] + _rate(sticker, gain, "+")
		)
	_panel.visible = not HudLayoutVisual.blocks_hud_actions()


static func _rate(sticker: String, per_minute: float, prefix := "") -> Array:
	var digits := ("%.1f" % per_minute).trim_suffix(".0")
	return ResourceAmounts.resource_amount(sticker, "%s%s/min" % [prefix, digits])


func _within_reach(entry: Dictionary, peer_id: int) -> bool:
	var body := get_parent().get_node_or_null(str(peer_id)) as Node2D
	if body == null or Interaction.player_dead(body):
		return false
	return (
		body.global_position.distance_to(_interaction.cell_center(entry["anchor"]))
		<= (Interaction.REACH + Interaction.REACH_SLACK)
	)


func _request_selected() -> void:
	if multiplayer.is_server():
		host_upgrade(_selected, multiplayer.get_unique_id())
	else:
		request_upgrade.rpc_id(1, _selected)


func host_upgrade(id: int, peer_id: int) -> bool:
	if not multiplayer.is_server():
		return false
	var entry: Dictionary = _map._structures.placement_details(id)
	if entry.get("owner") != peer_id or not _within_reach(entry, peer_id) or _health.hp(id) <= 0:
		return false
	var next := int(entry.get("upgrade_level", 0)) + 1
	var price := BuildingLevels.price(entry["name"], next)
	var local := peer_id == multiplayer.get_unique_id()
	var funds := BuildCosts.balance(_inventory) if local else _inventory.peer_balance(peer_id)
	if price == Vector2i.ZERO or not BuildCosts.shortage(funds, price).is_empty():
		return false
	if local and not BuildCosts.charge(_inventory, price):
		return false
	if not _map._structures.set_upgrade_level(id, next, _health.hp(id)):
		if local:
			BuildCosts.credit(_inventory, price)
		return false
	if not local:
		_interaction.issue_charge(peer_id, price)
	if not multiplayer.get_peers().is_empty():
		_apply_upgrade.rpc(id, next)
	return true


@rpc("any_peer", "reliable", "call_remote")
func request_upgrade(id: int) -> void:
	host_upgrade(id, multiplayer.get_remote_sender_id())


@rpc("authority", "reliable", "call_remote")
func _apply_upgrade(id: int, upgrade: int) -> void:
	_map._structures.set_upgrade_level(id, upgrade, _health.hp(id))
