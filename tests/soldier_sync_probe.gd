extends "res://tests/helpers/probe_base.gd"
## One peer of a soldier sync session. The HUD mode supplies a fixture host.

const ORDER_UNIT := "command_probe"
const ORDER_ENEMY := "orders_enemy"
const ORDER_LANE_CELLS := 9

var _place_error := ""
var _training_charge := Vector2i.ZERO
var _training_complete := false
var _saw_move := false
var _issued: Array = []
var _order_step := ""
var _order_trace := {}
var _empty_order_rejected := false
var _order_results := {}


func _run() -> void:
	var save := option("--save")
	var host := has_option("--host")
	var mode := option("--mode", "watch")
	if host and save == "":
		printerr("soldier_sync_probe: needs --port, --out, --save with --host, and the main scene")
		quit(1)
		return
	var main = await open_game(host)
	if main == null:
		printerr("soldier_sync_probe: needs --port, --out, --save with --host, and the main scene")
		quit(1)
		return
	main.get_node("CanvasLayer2/MainMenu").hide()
	if host:
		var error := host_saved_game(main, save)
		if error != "":
			printerr("soldier_sync_probe: could not host %s: %s" % [save, error])
			quit(1)
			return
		host_listening()
	else:
		await join_game(main)
	if mode in ["place", "orders", "orders_observer"]:
		install_round_trip(main)
	if mode == "place":
		if host:
			main.get_node("World/Mobs").set_physics_process(false)
			park_mobs(main)
	var world = main.get_node("World/worldMap")
	var requests: SoldierRequests = main.get_node("World/Soldiers")
	if mode in ["orders", "orders_observer"]:
		requests.map_order_result.connect(
			func(seq: int, accepted: bool, _formation_name: String) -> void:
				_order_results[str(seq)] = accepted
		)
	if mode == "hud":
		main.get_node("World/Mobs").set_physics_process(false)
		park_mobs(main)
	var phase := "idle"
	var budget := WaitBudget.new(90000)
	while game_active(main, budget):
		if main.multiplayer == null:
			break
		var me: Node2D = main.get_node_or_null("World/" + str(main.multiplayer.get_unique_id()))
		var ready := main.world_params != null and me != null
		if not host and mode == "place" and phase == "idle" and ready:
			phase = "working"
			_place_error = await _do_place(main, world, me, requests)
			_training_complete = _place_error.is_empty()
			phase = "done"
		if ready and host and mode == "place":
			phase = _host_removal_step(main, world, requests, phase)
		if ready and mode == "move" and phase == "idle":
			if host and main.multiplayer.get_peers().size() == 1:
				var client: int = main.multiplayer.get_peers()[0]
				var mobs: MobSpawner = main.get_node("World/Mobs")
				mobs.clear_mobs()
				mobs.set_physics_process(false)
				_place_error = _spawn_move_fixture(world, requests, client)
				phase = "done"
			elif not host:
				var unit := requests.get_node_or_null("command_probe") as Soldier
				if unit != null:
					var target := unit.position + Vector2(64, 0)
					_issued = _coords(target)
					requests.request_move.rpc_id(1, PackedStringArray(["command_probe"]), target)
					phase = "done"
		if ready and host and mode == "formation" and phase == "idle":
			if main.multiplayer.get_peers().size() == 1:
				_spawn_formation_fixture(main, requests)
				phase = "done"
		if ready and mode == "orders" and host and phase == "idle":
			if main.multiplayer.get_peers().size() == 1:
				var client: int = main.multiplayer.get_peers()[0]
				main.get_node("World/Mobs").set_physics_process(false)
				park_mobs(main)
				_place_error = _spawn_move_fixture(world, requests, client, ORDER_LANE_CELLS)
				_empty_order_rejected = not requests.host_set_order(1, "hold")
				phase = "done"
		if ready and mode in ["orders", "orders_observer"]:
			await _orders_step(main, me, requests, host)
		if ready and host and mode == "hud":
			_hud_fixture(requests, main.multiplayer.get_peers())
		if snapshot_due(main):
			_write(main, world, me, requests)
		await process_frame
	finish(main, func() -> void: _write(main, world, local_player(main), requests))


func _spawn_move_fixture(
	world: TileMap, requests: SoldierRequests, owner: int, lane_cells := 5
) -> String:
	# Command movement is checked away from the spawn fight.
	var spawn: Vector2i = world.resolve_player_spawn()
	var health := requests.get_node("../BuildingHealth") as BuildingHealth
	var sight := Tuning.value(&"soldiers.sight_range")
	var start: Variant = _search(
		world,
		func(cell: Vector2i) -> bool:
			if cell.distance_to(spawn) < 18.0:
				return false
			for i in lane_cells:
				var lane := cell + Vector2i(i, 0)
				if not world.predicted_clear(lane) or world.has_wall(lane):
					return false
				var at := world.to_global(world.map_to_local(lane))
				if not health.nearest_enemy(at, sight, owner).is_empty():
					return false
			return true
	)
	if start == null:
		return "no clear command lane"
	(
		requests
		. spawn_saved(
			{
				"name": "command_probe",
				"owner": owner,
				"order": "hold",
				"pos": world.to_global(world.map_to_local(start)),
				"seed": 11,
			}
		)
	)
	return ""


func _orders_step(main: Node, me: Node2D, requests: SoldierRequests, host: bool) -> void:
	var unit := requests.get_node_or_null(ORDER_UNIT) as Soldier
	if unit == null:
		return
	var command := (
		FileAccess.get_file_as_string(probe_out + ".step")
		if FileAccess.file_exists(probe_out + ".step")
		else ""
	)
	if command.is_empty() or command == _order_step:
		return
	var names := PackedStringArray([ORDER_UNIT])
	var target := Vector2(unit.global_position)
	match command:
		"enemy":
			requests.spawn_saved(
				{
					"name": ORDER_ENEMY,
					"owner": 1,
					"order": "hold",
					"pos": target + Vector2(128, 0),
					"hp": 1
				}
			)
		"attack":
			var enemy := requests.get_node_or_null(ORDER_ENEMY) as Soldier
			if enemy == null:
				return
			requests.request_move.rpc_id(1, names, enemy.global_position, "attack")
		"guard":
			requests.request_move.rpc_id(1, names, target + Vector2(-48, 0), "guard")
		"regroup":
			var post := target + Vector2(-48, 0)
			_place_error = await _wait_host_position(main, me, post, 5000)
			if not _place_error.is_empty():
				return
			requests.request_order.rpc_id(1, "regroup")
		"follow", "hold":
			requests.request_move.rpc_id(1, names, Vector2.ZERO, command)
		"foreign":
			requests.request_move.rpc_id(1, names, target + Vector2(48, 0), "guard", 1)
			requests.request_move.rpc_id(1, names, Vector2.ZERO, "follow", 2)
		"invalid":
			requests.request_move.rpc_id(1, names, Vector2.INF, "guard", 1)
			requests.request_move.rpc_id(1, names, target, "attack", 2)
			requests.request_move.rpc_id(1, names, Vector2(2097152, 0), "guard", 3)
			requests.request_move.rpc_id(1, names, Vector2.ZERO, "unknown", 4)
	if not host and not await wait_for_round_trip(main):
		_place_error = "no host round trip for " + command
	_order_step = command


func _hud_fixture(requests: SoldierRequests, peers: PackedInt32Array) -> void:
	var path := probe_out + ".step"
	if peers.size() != 1 or not FileAccess.file_exists(path):
		return
	var command: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not command is Dictionary or command.get("step", "") == _order_step:
		return
	_order_step = command["step"]
	if _order_step == "squad":
		var index := 0
		for pos: Array in command["positions"]:
			requests.spawn_saved(
				{
					"name": "orders_%d" % index,
					"owner": peers[0],
					"pos": Vector2(pos[0], pos[1]),
					"order": "hold"
				}
			)
			index += 1
	elif _order_step == "company":
		var coordinates: Array = command["positions"][0]
		var at := Vector2(coordinates[0], coordinates[1])
		var map := requests.get_parent().get_node("worldMap") as TileMap
		var cell := map.local_to_map(map.to_local(at))
		var members: Array[Vector2i] = []
		for i in 20:
			members.append(cell if i < 9 else cell + Vector2i.RIGHT)
		requests.spawn_saved(
			{
				"name": "orders_company",
				"owner": peers[0],
				"pos": at,
				"order": "guard",
				"move_target": at,
				"members": members,
				"hp": 118
			}
		)
	elif _order_step == "remove":
		requests.get_node("orders_0").queue_free()
	elif _order_step == "target":
		var pos: Array = command["positions"][0]
		requests.spawn_saved(
			{
				"name": ORDER_ENEMY,
				"owner": 1,
				"pos": Vector2(pos[0], pos[1]),
				"order": "hold",
				"hp": 8
			}
		)


func _orders_snapshot(requests: SoldierRequests) -> Dictionary:
	var unit := requests.get_node_or_null(ORDER_UNIT) as Soldier
	if unit == null:
		return {}
	var enemy := requests.get_node_or_null(ORDER_ENEMY) as Soldier
	_order_trace[unit.order] = true
	return {
		"step": _order_step,
		"results": _order_results,
		"owner": unit.owner_peer,
		"order": unit.order,
		"seen": _order_trace,
		"pos": _coords(unit.global_position),
		"target": _coords(unit.move_target),
		"attacks": unit.attacks,
		"enemy_alive": is_instance_valid(enemy) and enemy.hp > 0,
		"empty_order_rejected": _empty_order_rejected,
	}


func _spawn_formation_fixture(main: Node, requests: SoldierRequests) -> void:
	main.get_node("World/Mobs").set_physics_process(false)
	park_mobs(main)
	var map: TileMap = main.get_node("World/worldMap")
	var at := map.map_to_local(map.resolve_player_spawn())
	for i in 5:
		requests.spawn_saved(
			{"name": "squad_probe_%d" % i, "owner": 1, "order": "hold", "pos": at, "seed": i}
		)


func _formation_counts(requests: SoldierRequests) -> Array:
	var counts := requests.soldiers().map(func(unit: Soldier) -> int: return unit.member_count())
	counts.sort()
	return counts


func _coords(pos: Vector2) -> Array:
	return [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01)]


func _command_snapshot(requests: SoldierRequests) -> Dictionary:
	var unit := requests.get_node_or_null("command_probe") as Soldier
	if unit == null:
		return {}
	_saw_move = _saw_move or unit.order == "move"
	return {
		"saw_move": _saw_move,
		"row":
		[unit.owner_peer, unit.order, _coords(unit.global_position), _coords(unit.move_target)],
	}


func _do_place(main, world, me: Node2D, requests: SoldierRequests) -> String:
	var interaction: Interaction = main.get_node("World/Interaction")
	var structure_requests = main.get_node("World/StructureRequests")
	var inventory: Inventory = main.get_node("Inventory")
	var land: Variant = _search(
		world, func(cell: Vector2i) -> bool: return _barracks_ok(world, cell, 0)
	)
	if land == null:
		return "no clear barracks anchor"
	var err := await _ready_to_build(main, me, interaction.cell_center(land) + Vector2(0, 48))
	if err != "":
		return err
	var one: Array[Vector2i] = [land]
	var price := BuildCosts.price(BuildCosts.BARRACKS)
	await fund_fixture(main, price)
	if not structure_requests.place(BuildCosts.BARRACKS, one, 0):
		return "place was not sent"
	var builder: int = main.multiplayer.get_unique_id()
	if not await wait_for_state(func() -> bool: return _barracks_count(world, builder) >= 1, 8000):
		return "built barracks was not applied"
	err = await _ready_to_build(main, me, interaction.cell_center(land) + Vector2(0, 24))
	if err != "":
		return err
	var training_error := await _train_at_barracks(main, requests, inventory, land)
	if training_error.is_empty():
		training_error = await _buy_armour(main, requests, inventory, land)
	return training_error


func _train_at_barracks(
	main: Node, requests: SoldierRequests, inventory: Inventory, land: Vector2i
) -> String:
	await fund_fixture(main, Vector2i(32, 20))
	requests.train(land, 5)
	if not await wait_for_round_trip(main) or host_snapshot().get("pending_jobs") != 0:
		return "host did not confirm rejection of the partially affordable batch"

	# Fund two complete batches so that only the cap rejects the second one.
	await fund_fixture(main, Vector2i(48, 30))
	var before := BuildCosts.balance(inventory)
	requests.train(land, 2)
	requests.train(land, 5)
	requests.train(land, 5)
	if not await wait_for_round_trip(main):
		return "host did not acknowledge the pending training requests"
	if not await wait_for_state(
		func() -> bool: return host_snapshot().get("pending_jobs") == 5, 3000
	):
		return "host did not queue exactly one batch of five"
	if not await wait_for_state(func() -> bool: return _recruit_count(requests) == 5, 10000):
		return "batch of five did not spawn"
	requests.train(land, 5)
	if not await wait_for_round_trip(main):
		return "host did not acknowledge the request at the living soldier cap"
	_training_charge = before - BuildCosts.balance(inventory)
	return ""


func _buy_armour(
	main: Node, requests: SoldierRequests, inventory: Inventory, land: Vector2i
) -> String:
	await fund_fixture(main, Vector2i(25, 80))
	var world: TileMap = main.get_node("World/worldMap")
	var upgrades: ProductionUpgrades = main.get_node("World/ProductionUpgrades")
	var barracks_id: int = world.structure_placement_at(land)["id"]
	upgrades.upgrade(barracks_id)
	var upgraded := await wait_for_state(
		func() -> bool: return upgrades.placement(barracks_id).get("upgrade_level") == 1, 5000
	)
	if not upgraded or not await wait_for_round_trip(main):
		return "barracks upgrade did not replicate"
	var before_armour := BuildCosts.balance(inventory)
	requests.buy_armour(land)
	requests.buy_armour(land)
	var peer := main.multiplayer.get_unique_id()
	var fully_armoured := func(soldier: Soldier) -> bool:
		return soldier.armoured and soldier.hp == soldier.member_count() * 10
	if not await wait_for_state(
		func() -> bool:
			return (
				peer in requests.armoured_owners
				and _recruit_count(requests) == 5
				and requests.soldiers().all(fully_armoured)
			),
		5000
	):
		return "armour did not reach the owner and existing soldiers"
	if not await wait_for_round_trip(main):
		return "host did not acknowledge the armour purchase"
	if before_armour - BuildCosts.balance(inventory) != Vector2i(0, 60):
		return "armour did not charge exactly once"
	return ""


func _host_removal_step(main, world, requests: SoldierRequests, phase: String) -> String:
	var path := probe_out + ".step"
	if not FileAccess.file_exists(path):
		return phase
	var command := FileAccess.get_file_as_string(path)
	if command == "destroy" and phase == "idle":
		var structures: Dictionary = world.placed_structures()
		for id: int in structures:
			if structures[id]["name"] == "barracks":
				var health: BuildingHealth = main.get_node("World/BuildingHealth")
				if not health.host_damage(id, 100000, 1):
					_place_error = "host could not destroy client barracks"
				return "destroyed"
		_place_error = "no barracks to destroy"
		return "failed"
	if command == "kill" and phase == "destroyed":
		var soldiers := requests.soldiers()
		if soldiers.size() != 5:
			_place_error = "host did not retain the client's five soldiers"
		for soldier in soldiers:
			if not soldier.take_hit(1, 100000):
				_place_error = "host could not kill the client's soldier"
		return "done"
	return phase


func _ready_to_build(main, me: Node2D, where: Vector2) -> String:
	return await _wait_host_position(main, me, where, 5000)


func _wait_host_position(main, me: Node2D, where: Vector2, ms: int) -> String:
	var sync := me.get_node_or_null("MultiplayerSynchronizer")
	if sync is MultiplayerSynchronizer:
		(sync as MultiplayerSynchronizer).replication_interval = 0.0
	var peer_id := str(main.multiplayer.get_unique_id())
	var budget := WaitBudget.new(ms)
	while budget.has_time():
		_pin(me, where)
		if _host_sees_position(peer_id, where, 4.0):
			return ""
		await process_frame
	return "host did not ack the player at %s" % where


func _pin(me: Node2D, where: Vector2) -> void:
	me.global_position = where
	if me is CharacterBody2D:
		(me as CharacterBody2D).velocity = Vector2.ZERO


func _host_sees_position(peer_id: String, where: Vector2, slack: float) -> bool:
	var path := probe_out.get_base_dir().path_join("p0.json")
	if not FileAccess.file_exists(path):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return false
	var pos = data.get("peers", {}).get(peer_id, null)
	if not pos is Array or pos.size() < 2:
		return false
	return Vector2(float(pos[0]), float(pos[1])).distance_to(where) <= slack


func _until(cond: Callable, ms: int) -> bool:
	var budget := WaitBudget.new(ms)
	while budget.has_time():
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _barracks_count(world, owner: int) -> int:
	var n := 0
	for p in world.placed_structures().values():
		if str(p["name"]) == "barracks" and int(p["owner"]) == owner:
			n += 1
	return n


func _search(world, pred: Callable) -> Variant:
	var spawn: Vector2i = world.resolve_player_spawn()
	for r in range(0, 64):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var cell := spawn + Vector2i(dx, dy)
				if pred.call(cell):
					return cell
	return null


func _barracks_ok(world, cell: Vector2i, turns: int) -> bool:
	var one: Array[Vector2i] = [cell]
	if not (
		ConstructionPlacer.new(world).can_place_geometry(BuildCosts.BARRACKS, one, turns).is_empty()
	):
		return false
	return true


func _peer_id(main) -> String:
	if main == null or main.multiplayer == null:
		return ""
	return str(main.multiplayer.get_unique_id())


func _soldier_rows(requests: SoldierRequests) -> Array:
	var rows: Array = []
	for child in requests.get_children():
		if child is Soldier and child.state != Soldier.State.DYING:
			rows.append([str(child.name), child.owner_peer, child.order])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return str(a) < str(b))
	return rows


func _recruit_count(requests: SoldierRequests) -> int:
	var count := 0
	for unit: Soldier in requests.soldiers():
		count += unit.member_count()
	return count


func _soldier_ownership(requests: SoldierRequests) -> Array:
	var totals := {}
	for unit: Soldier in requests.soldiers():
		var key := Vector2i(unit.owner_peer, int(unit.armoured))
		var row: Array = totals.get_or_add(key, [unit.owner_peer, unit.armoured, 0, 0])
		row[2] += unit.hp
		row[3] += unit.member_count()
	var rows := totals.values()
	rows.sort_custom(func(a: Array, b: Array) -> bool: return str(a) < str(b))
	return rows


func _write(main, world, me: Node2D, requests: SoldierRequests) -> void:
	if probe_out == "":
		return
	var peers := {}
	var world_root: Node = null
	if main != null:
		world_root = main.get_node_or_null("World")
	if world_root != null:
		for child in world_root.get_children():
			if child is CharacterBody2D and str(child.name).is_valid_int():
				peers[str(child.name)] = [child.global_position.x, child.global_position.y]
	var inventory: Inventory = main.get_node("Inventory")
	var balance := BuildCosts.balance(inventory)
	var charges := {}
	if main.multiplayer.is_server():
		for peer in peers:
			var amount := inventory.issued_charges(int(peer))
			if amount != Vector2i.ZERO:
				charges[peer] = [amount.x, amount.y]
	var barracks := 0
	for entry in world.placed_structures().values():
		if entry["name"] == "barracks":
			barracks += 1
	write_result(
		{
			"id": _peer_id(main),
			"ready": main != null and main.world_params != null and me != null,
			"place_error": _place_error,
			"peers": peers,
			"soldiers": _soldier_ownership(requests),
			"barracks": barracks,
			"balance": [balance.x, balance.y],
			"issued_charges": charges,
			"training_complete": _training_complete,
			"training_charge": [_training_charge.x, _training_charge.y],
			"issued": _issued,
			"command": _command_snapshot(requests) if requests != null else {},
			"orders": _orders_snapshot(requests),
			"formation_counts": _formation_counts(requests) if requests != null else [],
			"pending_jobs": requests.pending_job_count() if requests != null else 0,
			"errors": _errors.snapshot(),
		}
	)
