class_name SoldierRequests
extends Node2D
## Host pipeline for soldier training and orders.

const TrainChip := preload("res://Scripts/ui/barracks_train_chip.gd")
const BarracksProximity := preload("res://Scripts/mechanics/npcs/barracks_proximity.gd")
const REMOTE_TRAIN_SLACK := 4.0

const MOVE_SEARCH_CELLS := 3
const MOVE_COORD_LIMIT := 1 << 20

const NEIGHBOR_CLOCK := [
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, 0),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
	Vector2i(-1, -1),
	Vector2i(1, -1)
]

const FORMATION_INTERVAL := 0.25

var _jobs: Array[Dictionary] = []
var _formation_cd := 0.0
var _formations := SoldierFormations.new()
var _next_index := {}
var _train_button: TrainChip
var _order_button: SoldierOrderRadial
var _proximity := BarracksProximity.new()
var _remote_pending: Dictionary[Vector2i, int] = {}


func _ready() -> void:
	var spawner := get_node_or_null("MultiplayerSpawner") as MultiplayerSpawner
	if spawner:
		spawner.spawn_function = _make_soldier
	multiplayer.peer_connected.connect(_sync_pending_to_peer)
	if DisplayServer.get_name() != "headless":
		_ensure_buttons()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if not _jobs.is_empty():
		advance(delta)
	_formation_cd -= delta
	if _formation_cd <= 0.0:
		_formation_cd = FORMATION_INTERVAL
		_formations.refresh(self)


func _process(_delta: float) -> void:
	if _train_button == null:
		return
	var peer := multiplayer.get_unique_id()
	_update_train_chip(peer)
	_order_button.visible = _living_for_owner(peer) > 0
	if _order_button.visible:
		HudToolRow.place_under_status(_order_button)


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


func train(anchor: Vector2i) -> void:
	if multiplayer.is_server():
		host_train(multiplayer.get_unique_id(), anchor)
		return
	var inventory := get_node_or_null("../../Inventory") as Inventory
	if inventory != null:
		var reported := BuildCosts.balance(inventory) + inventory.processed_charges
		request_train.rpc_id(1, anchor, reported)


func host_train(peer_id: int, anchor: Vector2i, reported := Vector2i.ZERO) -> bool:
	if not multiplayer.is_server():
		return false
	var map := _map()
	var body := get_parent().get_node_or_null(str(peer_id)) as Node2D
	if map == null or body == null or Interaction.player_dead(body):
		return false
	var entry := _barracks_entry(peer_id, anchor)
	if entry.is_empty():
		return false
	var slack := REMOTE_TRAIN_SLACK if peer_id != multiplayer.get_unique_id() else 0.0
	if _proximity.distance(map, entry, body.global_position) > BarracksProximity.OPEN + slack:
		return false
	if _slots_used(peer_id, anchor) >= int(Tuning.value(&"soldiers.cap_per_barracks")):
		return false
	var cost := _training_cost()
	if not _charge(peer_id, cost, reported):
		return false
	(
		_jobs
		. append(
			{
				"peer_id": peer_id,
				"anchor": anchor,
				"left": Tuning.value(&"soldiers.train_seconds"),
				"cost": cost,
			}
		)
	)
	_sync_pending(peer_id, anchor)
	return true


@rpc("any_peer", "reliable", "call_remote")
func request_train(anchor: Vector2i, reported: Vector2i) -> void:
	if not multiplayer.is_server():
		return
	host_train(multiplayer.get_remote_sender_id(), anchor, reported)


func host_set_order(peer_id: int, next := "") -> bool:
	if not multiplayer.is_server():
		return false
	if next.is_empty():
		next = "hold" if _owner_order(peer_id) == "follow" else "follow"
	if next not in ["follow", "hold"]:
		return false
	for child in get_children():
		if child is Soldier and child.is_owned_alive(peer_id):
			child.set_order(next)
	return true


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


func host_move(peer_id: int, names: PackedStringArray, target: Vector2) -> bool:
	if not multiplayer.is_server() or not target.is_finite():
		return false
	if maxf(absf(target.x), absf(target.y)) > MOVE_COORD_LIMIT:
		return false
	var body := get_parent().get_node_or_null(str(peer_id)) as Node2D
	var map := _map()
	if body == null or Interaction.player_dead(body) or map == null:
		return false
	var requested := {}
	for unit_name in names:
		requested[unit_name] = true
	var cell := map.local_to_map(map.to_local(target))
	var offsets: Array[Vector2i] = [Vector2i.ZERO]
	for radius in range(1, MOVE_SEARCH_CELLS + 1):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) == radius:
					offsets.append(Vector2i(x, y))
	offsets.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return (
				map.to_global(map.map_to_local(cell + a)).distance_squared_to(target)
				< (map.to_global(map.map_to_local(cell + b)).distance_squared_to(target))
			)
	)
	var assigned := false
	for unit: Soldier in soldiers():
		if not requested.has(str(unit.name)) or not unit.is_owned_alive(peer_id):
			continue
		for offset in offsets:
			var destination := map.to_global(map.map_to_local(cell + offset))
			if unit.can_stand_at(destination):
				unit.move_to(destination)
				offsets.erase(offset)
				assigned = true
				break
	return assigned


@rpc("any_peer", "reliable", "call_remote")
func request_move(names: PackedStringArray, target: Vector2) -> void:
	if multiplayer.is_server():
		host_move(multiplayer.get_remote_sender_id(), names, target)


func spawn_saved(row: Dictionary) -> Soldier:
	if not multiplayer.is_server():
		return null
	var spawner := get_node_or_null("MultiplayerSpawner") as MultiplayerSpawner
	if spawner == null:
		return null
	var name := str(row.get("name", "soldier_saved"))
	return spawner.spawn(_spawn_dict(name, row)) as Soldier


func soldiers() -> Array:
	return get_children().filter(
		func(n: Node) -> bool: return n is Soldier and not n.is_queued_for_deletion()
	)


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
		"hp": MobCatalog.stat(MobCatalog.SOLDIER, "hp"),
		"barracks_anchor": anchor,
		"seed": hash(Vector2i(peer_id, index)),
	}
	return spawner.spawn(_spawn_dict(node_name, data)) != null


static func spawn_cell(map: TileMap, anchor: Vector2i, rotation: int) -> Vector2:
	var base := StructurePlacer.load_named("barracks")
	if base == null:
		return Vector2.INF
	var structure := Structure.rotated(base, rotation)
	var footprint := StructurePlacer.footprint(structure, anchor)
	for off: Vector2i in NEIGHBOR_CLOCK:
		var cell: Vector2i = anchor + off
		if footprint.has(cell):
			continue
		if map.predicted_clear(cell):
			return map.map_to_local(cell)
	return Vector2.INF


func _spawn_dict(name: String, data: Dictionary) -> Dictionary:
	var saved_pos: Variant = data.get("pos", Vector2.ZERO)
	var pos := Vector2(float(saved_pos[0]), float(saved_pos[1]))
	var anchors := Soldier.read_members(data)
	return {
		"name": name,
		"type": MobCatalog.SOLDIER,
		"pos": pos,
		"seed": int(data.get("seed", 0)),
		"owner": int(data.get("owner", 0)),
		"order": str(data.get("order", "follow")),
		"hp": int(data.get("hp", MobCatalog.stat(MobCatalog.SOLDIER, "hp"))),
		"barracks_anchor": anchors[0],
		"members": anchors,
		"move_target": data.get("move_target", Vector2.ZERO),
	}


func _make_soldier(data: Dictionary) -> Node:
	var soldier: Soldier = load(Soldier.SOLDIER_SCENE).instantiate()
	soldier.name = data["name"]
	soldier.setup_soldier(data)
	return soldier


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


func _slots_used(peer_id: int, anchor: Vector2i) -> int:
	var count := _pending_count(peer_id, anchor)
	for soldier: Soldier in soldiers():
		if soldier.is_owned_alive(peer_id):
			count += soldier.member_anchors.count(anchor)
	return count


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
		receive_pending.rpc_id(peer_id, anchor, _pending_count(peer_id, anchor))


func _sync_pending_to_peer(peer_id: int) -> void:
	var counts: Dictionary[Vector2i, int] = {}
	for job in _jobs:
		if job["peer_id"] == peer_id:
			var anchor: Vector2i = job["anchor"]
			counts[anchor] = counts.get(anchor, 0) + 1
	for anchor in counts:
		receive_pending.rpc_id(peer_id, anchor, counts[anchor])


@rpc("authority", "reliable", "call_remote")
func receive_pending(anchor: Vector2i, count: int) -> void:
	if count > 0:
		_remote_pending[anchor] = count
	else:
		_remote_pending.erase(anchor)


static func _training_cost() -> Vector2i:
	return Vector2i(
		Tuning.value(&"soldiers.training_wood"), Tuning.value(&"soldiers.training_stone")
	)


func _charge(peer_id: int, cost: Vector2i, reported: Vector2i) -> bool:
	var inventory := get_node_or_null("../../Inventory") as Inventory
	if inventory == null:
		return false
	if peer_id == multiplayer.get_unique_id():
		return BuildCosts.charge(inventory, cost)
	var interaction := _interaction()
	if interaction == null:
		return false
	# Account for outstanding debits, as in the two-resource build requests.
	var charged := inventory.issued_charges(peer_id)
	if not BuildCosts.shortage(reported.max(charged) - charged, cost).is_empty():
		return false
	interaction.issue_charge(peer_id, cost)
	return true


func _refund(peer_id: int, cost: Vector2i) -> void:
	if peer_id == multiplayer.get_unique_id():
		receive_training_refund(cost)
	elif peer_id in multiplayer.get_peers():
		receive_training_refund.rpc_id(peer_id, cost)


@rpc("authority", "reliable", "call_remote")
func receive_training_refund(cost: Vector2i) -> void:
	var inventory := get_node_or_null("../../Inventory") as Inventory
	if inventory != null:
		BuildCosts.credit(inventory, cost)


func _update_train_chip(peer: int) -> void:
	var map := _map()
	var body := get_parent().get_node_or_null(str(peer)) as Node2D
	if map == null or body == null or Interaction.player_dead(body):
		_proximity.pinned_id = 0
		_train_button.hide()
		return
	var entry := _proximity.select(map, peer, body.global_position)
	_train_button.visible = not entry.is_empty()
	if entry.is_empty():
		return
	var anchor: Vector2i = entry["anchor"]
	var distance := _proximity.distance(map, entry, body.global_position)
	var cost := _training_cost()
	_train_button.present(cost, _train_reason(peer, anchor, distance, cost))
	var canvas := map.get_global_transform_with_canvas()
	var gate := canvas * map.map_to_local(anchor)
	_train_button.place_at(gate, canvas * map.to_local(body.global_position))


func _train_reason(peer: int, anchor: Vector2i, distance: float, cost: Vector2i) -> String:
	var full := _slots_used(peer, anchor) >= int(Tuning.value(&"soldiers.cap_per_barracks"))
	var inventory := get_node_or_null("../../Inventory") as Inventory
	return TrainChip.unavailable_reason(inventory, cost, full, distance <= BarracksProximity.OPEN)


func _living_for_owner(peer_id: int) -> int:
	var n := 0
	for child in get_children():
		if child is Soldier and child.owner_peer == peer_id and child.state != Soldier.State.DYING:
			n += 1
	return n


func _owner_order(peer_id: int) -> String:
	for child in get_children():
		if child is Soldier and child.is_owned_alive(peer_id) and child.order != "follow":
			return child.order
	return "follow"


func _ensure_buttons() -> void:
	var hud := get_node_or_null("/root/Flagoria/CanvasLayer1") as CanvasLayer
	if hud == null:
		return
	_train_button = TrainChip.new()
	_train_button.name = "TrainButton"
	_train_button.hide()
	_train_button.pressed.connect(_on_train_pressed)
	hud.add_child(_train_button)
	_order_button = SoldierOrderRadial.new()
	_order_button.name = "SoldierOrderButton"
	_order_button.hide()
	_order_button.choice_confirmed.connect(_on_order_confirmed)
	hud.add_child(_order_button)
	var menu := hud.get_node("InGameMenu")
	hud.move_child(_train_button, menu.get_index())
	hud.move_child(_order_button, menu.get_index())


func _on_train_pressed() -> void:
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
	if _train_reason(peer, anchor, distance, _training_cost()).is_empty():
		train(anchor)


func _on_order_confirmed(next: String) -> void:
	if next == "move":
		var path := "%d/SoldierCommand" % multiplayer.get_unique_id()
		var command := get_parent().get_node_or_null(path) as SoldierCommand
		if command != null:
			command.arm_move_to()
	elif multiplayer.is_server():
		host_set_order(multiplayer.get_unique_id(), next)
	else:
		request_order.rpc_id(1, next)
