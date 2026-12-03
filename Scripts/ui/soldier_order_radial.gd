class_name SoldierOrderRadial
extends Button
## Opens the local order picker for living soldiers owned by this peer.

signal choice_confirmed(order: String)

const RADIAL_PATH := "SoldierRadial"
const ORDERS: PackedStringArray = ["follow", "move", "hold", "attack", "guard", "regroup"]

var _radial: RadialMenu
var _current_order := ""
var _entries: Array[RadialMenu.Entry] = []


func _ready() -> void:
	accessibility_name = "Soldier orders"
	tooltip_text = "Soldier orders"
	RoundHudStyle.apply_disc(self, "soldier_order")
	RoundHudStyle.add_action_caption(self).text = "Orders"
	_entries = [
		_entry("Follow", "soldier_order", "Follow the player."),
		_entry("Move to", "wheel_command", "Long-press the map to send your soldiers."),
		_entry("Hold", "pick_guard", "Stay at the current position."),
		_entry("Attack", "wheel_sword", "Long-press an enemy to focus the squad on that target."),
		_entry("Guard", "pick_guard", "Long-press the map to defend that position."),
		_entry("Regroup", "soldier_order", "Gather the squad near your current position."),
	]
	_radial = RadialMenu.new()
	_radial.name = RADIAL_PATH
	var hud := get_parent() as CanvasLayer
	hud.get_parent().add_child.call_deferred(_radial)
	_radial.confirmed.connect(_confirm)
	hud.visibility_changed.connect(_close)
	visibility_changed.connect(_close)
	pressed.connect(_open)


func _entry(title: String, icon: String, detail: String) -> RadialMenu.Entry:
	return RadialMenu.Entry.new(title, RoundHudStyle.texture(icon + "_normal"), detail)


func show_current_order(order: String) -> void:
	if order == _current_order:
		return
	_current_order = order
	var index := ORDERS.find(order)
	var label := "Mixed orders" if order == "mixed" else order.capitalize()
	if index >= 0:
		label = _entries[index].title
	tooltip_text = "Soldier orders · " + label
	accessibility_description = label


func _open() -> void:
	if _radial.is_node_ready() and not HudLayoutVisual.blocks_hud_actions():
		_radial.open(
			_entries, tooltip_text + " · Single tap explains — double tap orders", true, -PI * 0.5
		)


func _close() -> void:
	if is_instance_valid(_radial):
		_radial.dismiss()


func _confirm(index: int) -> void:
	choice_confirmed.emit(ORDERS[index])
