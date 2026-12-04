class_name Inventory
extends Node
## Resources the local player has gathered or spent. Each peer has its own
## inventory, and PlayerSave stores its wood and stone balances.

signal changed(resource: StringName, count: int)

const WOOD := &"wood"
const STONE := &"stone"

## Keep issued and processed charges separate so requests cannot reuse a balance
## while an earlier host charge is still in flight.
var processed_charges := Vector2i.ZERO
var _issued_charges: Dictionary[int, Vector2i] = {}
var _counts := {}
var _peer_balances: Dictionary[int, Vector2i] = {}


func _ready() -> void:
	multiplayer.peer_disconnected.connect(
		func(peer_id: int) -> void: _issued_charges.erase(peer_id)
	)
	multiplayer.connected_to_server.connect(func() -> void: processed_charges = Vector2i.ZERO)


func record_charge(peer_id: int, amount: Vector2i) -> void:
	_issued_charges[peer_id] = issued_charges(peer_id) + amount
	record_peer_credit(peer_id, -amount)


func issued_charges(peer_id: int) -> Vector2i:
	return _issued_charges.get(peer_id, Vector2i.ZERO)


func record_peer_credit(peer_id: int, amount: Vector2i) -> void:
	var before := peer_balance(peer_id)
	_peer_balances[peer_id] = Vector2i(
		clampi(before.x + amount.x, 0, 2147483647), clampi(before.y + amount.y, 0, 2147483647)
	)


func peer_balance(peer_id: int) -> Vector2i:
	return _peer_balances.get(peer_id, Vector2i.ZERO)


func set_peer_balance(peer_id: int, balance: Vector2i) -> void:
	_peer_balances[peer_id] = balance.max(Vector2i.ZERO)


func forget_peer_balance(peer_id: int) -> void:
	_peer_balances.erase(peer_id)


func restore_balance(balance: Vector2i) -> void:
	add(WOOD, balance.x - count_of(WOOD))
	add(STONE, balance.y - count_of(STONE))


func add(resource: StringName, amount := 1) -> int:
	## Add `amount` of `resource` and return the new count.
	var count: int = _counts.get(resource, 0) + amount
	_counts[resource] = count
	changed.emit(resource, count)
	return count


func count_of(resource: StringName) -> int:
	return _counts.get(resource, 0)


func spend(resource: StringName, amount: int) -> bool:
	## Take `amount` of `resource` and emit `changed`. False, and nothing
	## taken or emitted, when the count is below `amount` or `amount` is
	## negative. Spending 0 always succeeds.
	var count := count_of(resource)
	if amount < 0 or count < amount:
		return false
	_counts[resource] = count - amount
	changed.emit(resource, count - amount)
	return true


static func issue_yields(
	interaction: Node, peer_id: int, cell: Vector2i, yields: Dictionary
) -> void:
	if peer_id == interaction.multiplayer.get_unique_id():
		interaction.receive_yields(cell, yields)
		return
	var inventory := interaction.get_node_or_null("../../Inventory") as Inventory
	if inventory != null:
		inventory.record_peer_credit(
			peer_id, Vector2i(yields.get(Inventory.WOOD, 0), yields.get(Inventory.STONE, 0))
		)
	interaction.receive_yields.rpc_id(peer_id, cell, yields)
