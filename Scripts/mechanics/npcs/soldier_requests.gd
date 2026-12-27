class_name SoldierRequests
extends Node2D
## Host pipeline for soldier training and orders.

signal map_order_result(sequence: int, accepted: bool, formation_name: String)

const BarracksProximity := preload("res://Scripts/mechanics/npcs/barracks_proximity.gd")
const REMOTE_TRAIN_SLACK := 4.0
const TRAIN_QUANTITIES: Array[int] = [1, 5, 10]

const FORMATION_INTERVAL := 0.25

var armoured_owners: Array[int] = []

var _jobs: Array[Dictionary] = []
var _formation_cd := 0.0
var _formations := SoldierFormations.new()
var _next_index := {}
var _proximity := BarracksProximity.new()
var _remote_pending: Dictionary[Vector2i, int] = {}


func _ready() -> void:
	var spawner := get_node_or_null("MultiplayerSpawner") as MultiplayerSpawner
	if spawner:
		spawner.spawn_function = Soldier.make_spawned
	multiplayer.peer_connected.connect(_sync_pending_to_peer)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if not _jobs.is_empty():
		advance(delta)
	_formation_cd -= delta
	if _formation_cd <= 0.0:
		_formation_cd = FORMATION_INTERVAL
		_formations.refresh(self)


func pending_job_count() -> int:
	return _jobs.size()


func advance(seconds: float) -> void:
	if not multiplayer.is_server() or seconds <= 0.0:
		return
	var finished: Array[int] = []
	for i in _jobs.size():
		var job: Dictionary = _jobs[i]
		job["left"] = float(job["left"]) - seconds
		if job["left"] <= 0.0:
			finished.append(i)
			if not _spawn_job(job):
				_refund(job["peer_id"], job["cost"])
	for i in range(finished.size() - 1, -1, -1):
		var job: Dictionary = _jobs.pop_at(finished[i])
		_sync_pending(job["peer_id"], job["anchor"])


func train(anchor: Vector2i, quantity := 1) -> void:
	if multiplayer.is_server():
		host_train(multiplayer.get_unique_id(), anchor, quantity)
		return
	var inventory := get_node_or_null("../../Inventory") as Inventory
	if inventory != null:
		request_train.rpc_id(1, anchor, quantity)


func host_train(peer_id: int, anchor: Vector2i, quantity := 1) -> bool:
	if not multiplayer.is_server() or quantity not in TRAIN_QUANTITIES:
		return false
	if not _can_use_barracks(peer_id, anchor):
		return false
	if quantity > _slots_available(peer_id, anchor):
		return false
	var cost := _training_cost()
	if not _charge(peer_id, cost * quantity):
		return false
	var job := {
		"peer_id": peer_id,
		"anchor": anchor,
		"left": Tuning.value(&"soldiers.train_seconds"),
		"cost": cost,
	}
	for _index in quantity:
		_jobs.append(job.duplicate())
	_sync_pending(peer_id, anchor)
	return true


@rpc("any_peer", "reliable", "call_remote")
func request_train(anchor: Vector2i, quantity := 1) -> void:
	if not multiplayer.is_server():
		return
	host_train(multiplayer.get_remote_sender_id(), anchor, quantity)


func buy_armour(anchor: Vector2i) -> bool:
	if multiplayer.is_server():
		return _host_buy_armour(multiplayer.get_unique_id(), anchor)
	return rpc_id(1, &"_request_armour", anchor) == OK


@rpc("any_peer", "reliable", "call_remote")
func _request_armour(anchor: Vector2i) -> void:
	if multiplayer.is_server():
		_host_buy_armour(multiplayer.get_remote_sender_id(), anchor)


func _host_buy_armour(peer_id: int, anchor: Vector2i) -> bool:
	if (
		not multiplayer.is_server()
		or peer_id in armoured_owners
		or not _can_use_barracks(peer_id, anchor)
	):
		return false
	if not _charge(peer_id, SoldierStats.ARMOUR_COST):
		return false
	armoured_owners.append(peer_id)
	for soldier: Soldier in soldiers():
		if soldier.is_owned_alive(peer_id):
			soldier.equip_armour()
	_sync_armour(peer_id)
	return true


func _sync_armour(peer_id: int) -> void:
	if peer_id in armoured_owners and peer_id in multiplayer.get_peers():
		_receive_armour.rpc_id(peer_id)


@rpc("authority", "reliable", "call_remote")
func _receive_armour() -> void:
	var peer := multiplayer.get_unique_id()
	if peer not in armoured_owners:
		armoured_owners.append(peer)


func _can_use_barracks(peer_id: int, anchor: Vector2i) -> bool:
	var map := _map()
	var body := get_parent().get_node_or_null(str(peer_id)) as Node2D
	if map == null or body == null or Interaction.player_dead(body):
		return false
	var entry := _barracks_entry(peer_id, anchor)
	var slack := REMOTE_TRAIN_SLACK if peer_id != multiplayer.get_unique_id() else 0.0
	return (
		not entry.is_empty()
		and _proximity.distance(map, entry, body.global_position) <= BarracksProximity.OPEN + slack
	)


func host_set_order(peer_id: int, next := "") -> bool:
	if not multiplayer.is_server():
		return false
	var body := get_parent().get_node_or_null(str(peer_id))
	if body == null or Interaction.player_dead(body):
		return false
	if next.is_empty():
		next = "hold" if _owner_order(peer_id) == "follow" else "follow"
	if next == "regroup":
		return SoldierFormations.regroup(self, peer_id)
	if next not in ["follow", "hold"]:
		return false
	var applied := false
	for unit: Soldier in soldiers():
		if unit.is_owned_alive(peer_id):
			unit.set_order(next)
			applied = true
	return applied


@rpc("any_peer", "reliable", "call_remote")
func request_order(next := "") -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	host_set_order(sender, next)


func capture_training() -> Array:
	var rows := []
	for job in _jobs:
		var anchor: Vector2i = job["anchor"]
		var cost: Vector2i = job["cost"]
		rows.append([job["peer_id"], anchor.x, anchor.y, job["left"], cost.x, cost.y])
	return rows


func restore_training(rows: Array) -> void:
	if not multiplayer.is_server():
		return
	_jobs.clear()
	for row in rows:
		if not row is Array or row.size() != 6 or not row.all(_finite_number):
			continue
		if row[0] < 1 or row[3] <= 0 or row[4] < 0 or row[5] < 0:
			continue
		(
			_jobs
			. append(
				{
					"peer_id": int(row[0]),
					"anchor": Vector2i(row[1], row[2]),
					"left": float(row[3]),
					"cost": Vector2i(row[4], row[5]),
				}
			)
		)


static func _finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)


func host_move(
	peer_id: int,
	names: PackedStringArray,
	target: Vector2,
	next := "move",
	send_count := 0,
	expected_count := 0
) -> bool:
	return host_order(peer_id, names, target, next, send_count, expected_count) != null


func host_order(
	peer_id: int,
	names: PackedStringArray,
	target: Vector2,
	next := "move",
	send_count := 0,
	expected_count := 0
) -> Soldier:
	if not multiplayer.is_server():
		return null
	return _formations.order_at(self, peer_id, names, target, next, send_count, expected_count)


@rpc("any_peer", "reliable", "call_remote")
func request_move(
	names: PackedStringArray,
	target: Vector2,
	next := "move",
	sequence := 0,
	send_count := 0,
	expected_count := 0
) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var recipient := host_order(sender, names, target, next, send_count, expected_count)
	if sequence > 0:
		var formation_name := str(recipient.name) if recipient != null and send_count > 0 else ""
		receive_map_order_result.rpc_id(sender, sequence, recipient != null, formation_name)


@rpc("authority", "reliable", "call_remote")
func receive_map_order_result(sequence: int, accepted: bool, formation_name: String) -> void:
	map_order_result.emit(sequence, accepted, formation_name)


func spawn_saved(row: Dictionary) -> Soldier:
	if not multiplayer.is_server():
		return null
	var spawner := get_node_or_null("MultiplayerSpawner") as MultiplayerSpawner
	if spawner == null:
		return null
	var name := str(row.get("name", "soldier_saved"))
	var saved := Soldier.spawn_payload(name, row, int(row.get("owner", 0)) in armoured_owners)
	var map := _map()
	if map != null:
		saved["pos"] = StartCastle.clear_saved_position(map, saved["pos"])
	if not WorldCellQueries.position_on_land(map, to_global(saved["pos"])):
		return null
	return spawner.spawn(saved) as Soldier


func soldiers() -> Array:
	return get_children().filter(
		func(n: Node) -> bool: return n is Soldier and not n.is_queued_for_deletion()
	)


func rebind_owner(from: int, to: int) -> void:
	if not multiplayer.is_server():
		return
	for soldier: Soldier in soldiers():
		if soldier.owner_peer == from:
			soldier.owner_peer = to
	for job in _jobs:
		if job["peer_id"] == from:
			job["peer_id"] = to
	if from in armoured_owners:
		armoured_owners.erase(from)
		if to not in armoured_owners:
			armoured_owners.append(to)
	_sync_armour(to)
	_sync_pending_to_peer(to)


func _spawn_job(job: Dictionary) -> bool:
	var peer_id: int = job["peer_id"]
	var anchor: Vector2i = job["anchor"]
	var entry := _barracks_entry(peer_id, anchor)
	var spawner := get_node_or_null("MultiplayerSpawner") as MultiplayerSpawner
	if entry.is_empty() or spawner == null:
		return false
	var pos := spawn_cell(_map(), anchor, int(entry.get("rotation", 0)))
	if pos == Vector2.INF:
		return false
	var index := int(_next_index.get(peer_id, 0))
	var node_name := "soldier_%d_%d" % [peer_id, index]
	while has_node(NodePath(node_name)):
		index += 1
		node_name = "soldier_%d_%d" % [peer_id, index]
	_next_index[peer_id] = index + 1
	var data := {
		"pos": pos,
		"owner": peer_id,
		"order": "follow",
		"barracks_anchor": anchor,
		"seed": hash(Vector2i(peer_id, index)),
	}
	return spawner.spawn(Soldier.spawn_payload(node_name, data, peer_id in armoured_owners)) != null


static func spawn_cell(map: TileMap, anchor: Vector2i, rotation: int) -> Vector2:
	return BarracksProximity.spawn_cell(map, anchor, rotation)


func _map() -> TileMap:
	return get_parent().get_node_or_null("worldMap") as TileMap


func _interaction() -> Interaction:
	return get_parent().get_node_or_null("Interaction") as Interaction


func _barracks_entry(peer_id: int, anchor: Vector2i) -> Dictionary:
	var map := _map()
	if map == null:
		return {}
	var entry: Dictionary = map.structure_placement_at(anchor)
	if BarracksProximity.owned(entry, peer_id) and entry.get("anchor") == anchor:
		return entry
	return {}


func _slots_available(peer_id: int, anchor: Vector2i) -> int:
	var count := _pending_count(peer_id, anchor)
	for soldier: Soldier in soldiers():
		if soldier.is_owned_alive(peer_id):
			count += soldier.member_anchors.count(anchor)
	return maxi(0, int(Tuning.value(&"soldiers.cap_per_barracks")) - count)


func _pending_count(peer_id: int, anchor: Vector2i) -> int:
	if not multiplayer.is_server():
		return _remote_pending.get(anchor, 0)
	var count := 0
	for job in _jobs:
		if int(job["peer_id"]) == peer_id and job["anchor"] == anchor:
			count += 1
	return count


func _sync_pending(peer_id: int, anchor: Vector2i) -> void:
	if peer_id != multiplayer.get_unique_id() and peer_id in multiplayer.get_peers():
		_receive_pending.rpc_id(peer_id, anchor, _pending_count(peer_id, anchor))


func _sync_pending_to_peer(peer_id: int) -> void:
	if peer_id not in multiplayer.get_peers():
		return
	var counts: Dictionary[Vector2i, int] = {}
	for job in _jobs:
		if job["peer_id"] == peer_id:
			var anchor: Vector2i = job["anchor"]
			counts[anchor] = counts.get(anchor, 0) + 1
	for anchor in counts:
		_receive_pending.rpc_id(peer_id, anchor, counts[anchor])


@rpc("authority", "reliable", "call_remote")
func _receive_pending(anchor: Vector2i, count: int) -> void:
	if count > 0:
		_remote_pending[anchor] = count
	else:
		_remote_pending.erase(anchor)


static func _training_cost() -> Vector2i:
	return Vector2i(
		Tuning.value(&"soldiers.training_wood"), Tuning.value(&"soldiers.training_stone")
	)


func _charge(peer_id: int, cost: Vector2i) -> bool:
	var inventory := get_node_or_null("../../Inventory") as Inventory
	if inventory == null:
		return false
	if peer_id == multiplayer.get_unique_id():
		return BuildCosts.charge(inventory, cost)
	var interaction := _interaction()
	if interaction == null:
		return false
	if not BuildCosts.shortage(inventory.peer_balance(peer_id), cost).is_empty():
		return false
	interaction.issue_charge(peer_id, cost)
	return true


func _refund(peer_id: int, cost: Vector2i) -> void:
	if peer_id == multiplayer.get_unique_id():
		_receive_training_refund(cost)
	elif peer_id in multiplayer.get_peers():
		var inventory := get_node_or_null("../../Inventory") as Inventory
		if inventory != null:
			inventory.record_peer_credit(peer_id, cost)
		_receive_training_refund.rpc_id(peer_id, cost)


@rpc("authority", "reliable", "call_remote")
func _receive_training_refund(cost: Vector2i) -> void:
	var inventory := get_node_or_null("../../Inventory") as Inventory
	if inventory != null:
		BuildCosts.credit(inventory, cost)


func training_offer() -> Dictionary:
	## Read the local training offer and pin its barracks while in range.
	var peer := multiplayer.get_unique_id()
	var map := _map()
	var body := get_parent().get_node_or_null(str(peer)) as Node2D
	if map == null or body == null or Interaction.player_dead(body):
		_proximity.pinned_id = 0
		return {}
	var entry := _proximity.select(map, peer, body.global_position)
	if entry.is_empty():
		return {}
	var anchor: Vector2i = entry["anchor"]
	var distance := _proximity.distance(map, entry, body.global_position)
	var unit_cost := _training_cost()
	var slots := _slots_available(peer, anchor)
	var inventory := get_node_or_null("../../Inventory") as Inventory
	var presets: Array[Dictionary] = []
	for quantity in TRAIN_QUANTITIES:
		presets.append(_training_preset(quantity, unit_cost * quantity, slots, distance, inventory))
	return {
		"anchor": anchor,
		"presets": presets,
		"armour_reason": _armour_reason(peer, distance),
		"armour_missing": _armour_shortage(inventory),
	}


static func _armour_shortage(inventory: Inventory) -> int:
	if inventory == null:
		return 0
	return maxi(0, SoldierStats.ARMOUR_COST.y - BuildCosts.balance(inventory).y)


static func _training_preset(
	quantity: int, cost: Vector2i, slots: int, distance: float, inventory: Inventory
) -> Dictionary:
	var reason := ""
	var missing := Vector2i.ZERO
	if slots == 0:
		reason = "barracks full"
	elif quantity > slots:
		reason = "1 slot left" if slots == 1 else "%d slots left" % slots
	elif inventory == null:
		reason = "unavailable"
	else:
		var balance := BuildCosts.balance(inventory)
		reason = BuildCosts.shortage(balance, cost)
		missing = (cost - balance).max(Vector2i.ZERO)
		if reason.is_empty() and distance > BarracksProximity.OPEN:
			reason = "step closer"
	return {"quantity": quantity, "cost": cost, "reason": reason, "missing": missing}


func _armour_reason(peer: int, distance: float) -> String:
	if peer in armoured_owners:
		return "Armour upgraded"
	var inventory := get_node_or_null("../../Inventory") as Inventory
	if inventory == null:
		return "unavailable"
	var shortage := BuildCosts.shortage(BuildCosts.balance(inventory), SoldierStats.ARMOUR_COST)
	if not shortage.is_empty():
		return shortage
	return "" if distance <= BarracksProximity.OPEN else "step closer"


func _owner_order(peer_id: int) -> String:
	for child in get_children():
		if child is Soldier and child.is_owned_alive(peer_id) and child.order != "follow":
			return child.order
	return "follow"


func train_at_current_barracks(quantity: int) -> void:
	if quantity not in TRAIN_QUANTITIES:
		return
	var peer := multiplayer.get_unique_id()
	var map := _map()
	var body := get_parent().get_node_or_null(str(peer)) as Node2D
	if map == null or body == null or Interaction.player_dead(body):
		return
	var entry := _proximity.current(map, peer)
	if entry.is_empty():
		return
	var anchor: Vector2i = entry["anchor"]
	var distance := _proximity.distance(map, entry, body.global_position)
	var slots := _slots_available(peer, anchor)
	var inventory := get_node_or_null("../../Inventory") as Inventory
	var preset := _training_preset(
		quantity, _training_cost() * quantity, slots, distance, inventory
	)
	if preset["reason"].is_empty():
		train(anchor, quantity)
