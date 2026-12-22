extends "res://tests/helpers/probe_base.gd"
## The host stages gameplay after the first peer is ready. The late peer reads
## its state only after the join clock and a reliable round trip have arrived.

const Digest := preload("res://tests/helpers/late_join_digest.gd")
const WAIT_MS := 10000
const STARTUP_MS := 20000
const RETURNING_SOLDIER := "returning_guard"
const RETURNING_USERNAME := "River"
const DISCOVERED_CHUNK := Vector2i(-22, 13)

var world_map: TileMap
var builder: Node2D
var requests: StructureRequests
var interaction: Interaction


func _run() -> void:
	var hosting := has_option("--host")
	var main := await open_game(hosting)
	if main == null:
		quit(1)
		return
	install_round_trip(main)
	main.get_node("CanvasLayer2/MainMenu").hide()
	if has_option("--save-cycle"):
		if hosting:
			await save_cycle_host(main)
		else:
			await save_cycle_client(main)
	elif hosting:
		await host_session(main)
	else:
		await join_session(main)
	await wait_for_state(func() -> bool: return FileAccess.file_exists(probe_out + ".stop"), 30000)
	if hosting and has_option("--save-cycle") and is_instance_valid(main):
		main.quit_game()
	else:
		quit()


func host_session(main: Node) -> void:
	root.get_node("GameSettings").set_mob_rate(0.0, false)
	if not host_saved_game(main, option("--save")).is_empty():
		write_result({"stage": "listen"})
		return
	host_listening()
	var first_out := probe_out.get_base_dir().path_join("p1.json")
	if not await wait_for_state(
		func() -> bool: return HostListen.read_probe_result(first_out).get("joined", false), WAIT_MS
	):
		write_result({"stage": "first peer"})
		return
	var error := stage_features(main)
	if not error.is_empty():
		write_result({"stage": error}, true)
		return
	write_result({"stage": "ready"})
	if await wait_for_peers(main, 2, STARTUP_MS):
		publish_state(main)


func join_session(main: Node) -> void:
	if has_option("--late"):
		# Hold the replica's map clock so the cut ages are captured at join.
		main.get_node("World/worldMap").set_process(false)
	if not await join_ready(main):
		write_result({"error": "join did not settle"}, true)
		return
	if has_option("--late") and has_option("--regen-after-publication"):
		if (
			not await wait_for_state(
				func() -> bool: return host_snapshot().get("regen_attempted", false), WAIT_MS
			)
			or not await wait_for_round_trip(main)
		):
			write_result({"error": "post-publication regen attempt did not settle"}, true)
			return
	write_result({"joined": true}, true)
	if has_option("--late"):
		# The host body's own state reply can arrive after the join round trip.
		# Still publish the actual values on timeout so the test reports the mismatch.
		await wait_for_state(_has_host_health.bind(main), WAIT_MS)
		publish_state(main)


func _has_host_health(main: Node) -> bool:
	var body_health := main.get_node_or_null("World/1/Health") as PlayerHealth
	if body_health == null:
		return false
	var host: Dictionary = host_snapshot().get("state", {})
	for row: Array in host.get("health", []):
		if row[0] == "player" and row[1] == "1":
			return body_health.health == int(row[2])
	return false


func join_ready(main: Node, appearance := {}) -> bool:
	await HostListen.join_when_host_listening(main, probe_port, probe_out, appearance)
	return (
		await wait_for_state(
			func() -> bool:
				return main.world_params != null and local_player(main) != null and clock().synced,
			WAIT_MS
		)
		and await wait_for_round_trip(main)
	)


func save_cycle_host(main: Node) -> void:
	root.get_node("GameSettings").set_mob_rate(0.0, false)
	var error := host_saved_game(main, option("--save"))
	if not error.is_empty():
		write_result({"error": error}, true)
		return
	prepare_construction(main)
	main.get_node("PlayerSessions").choose_initial_appearance(1, {"color": "red", "emblem": "none"})
	host_listening()
	if has_option("--reload"):
		await publish_reloaded_world(main)
		return
	if not await wait_for_peers(main, 1, WAIT_MS):
		write_result({"error": "first peer did not connect"}, true)
		return
	var peer := int(main.multiplayer.get_peers()[0])
	var interaction: Interaction = main.get_node("World/Interaction")
	Inventory.issue_yields(
		interaction, peer, Vector2i.ZERO, {Inventory.WOOD: 17, Inventory.STONE: 9}
	)
	var first := probe_out.get_base_dir().path_join("p1.json")
	var visitor := main.get_node("World/" + str(peer)) as Node2D
	if not await wait_for_state(
		func() -> bool:
			var report := HostListen.read_probe_result(first)
			var at: Variant = PlayerSave.position_of(report.get("before", {}))
			return at is Vector2 and visitor.position.is_equal_approx(at),
		WAIT_MS
	):
		write_result({"error": "client position did not reach host"}, true)
		return
	fund_construction(main)
	error = stage_construction(main, false)
	if not error.is_empty():
		write_result({"error": error}, true)
		return
	var gate := _place_returning_wall(visitor, peer)
	if gate == Vector2i.MAX or not _stage_returning_soldier(main, visitor, peer, gate):
		write_result({"error": "returning client wall or soldier fixture did not fit"}, true)
		return
	var discovery := main.get_node("Discovery") as DiscoveryPoints
	discovery.observe(peer, DISCOVERED_CHUNK)
	discovery.observe(peer, DISCOVERED_CHUNK)
	world_map.mine_production.advance(7.25)
	world_map.sawmill_production.advance(11.5)
	var snapshot := saved_world_state(main)
	var player := player_state(main)
	var menu := main.get_node("CanvasLayer1/InGameMenu")
	main.save_name = option("--save").get_file().get_basename()
	var result: Dictionary = menu.save_world()
	var saved: WorldSave = (
		MapSave.load_world(result["path"])["world"] if result["error"] == "" else null
	)
	write_result(
		{
			"saved": saved != null,
			"named_progress": saved != null and saved.client_progress.has("river"),
			"error": result["error"],
			"state": snapshot,
			"player": player,
			"paid_chunks": discovery.save_found(),
			"peers": main.multiplayer.get_peers().size(),
			"gate": [gate.x, gate.y],
		},
		true
	)


func _place_returning_wall(visitor: Node2D, peer: int) -> Vector2i:
	var origin := world_map.local_to_map(visitor.position)
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var offset := Vector2i(dx, dy)
			if offset == Vector2i.ZERO or offset.length_squared() > 4:
				continue
			var cell := origin + offset
			var footprint: Array[Vector2i] = [cell]
			if (
				world_map.ground_is_walkable(world_map.predict_cell(cell)[0])
				and world_map.place_wall_cells(footprint, peer)
			):
				return cell
	return Vector2i.MAX


func _stage_returning_soldier(main: Node, visitor: Node2D, peer: int, gate: Vector2i) -> bool:
	# Let the returning player arrive at the saved pose without overlapping the fixture soldier.
	var origin := world_map.local_to_map(visitor.position)
	var cell := Vector2i.MAX
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var candidate: Vector2i = origin + direction * 3
		if world_map.predicted_clear(candidate):
			cell = candidate
			break
	if cell == Vector2i.MAX:
		return false
	var soldiers := main.get_node("World/Soldiers") as SoldierRequests
	var soldier := soldiers.spawn_saved(
		{
			"name": RETURNING_SOLDIER,
			"pos": world_map.map_to_local(cell),
			"owner": peer,
			"order": "hold",
			"barracks_anchor": gate,
			"members": [gate]
		}
	)
	if soldier == null:
		return false
	soldier.set_physics_process(false)
	return true


func _sees_returning_owner(main: Node, owner: int) -> bool:
	var map := main.get_node("World/worldMap") as TileMap
	var soldier := main.get_node_or_null("World/Soldiers/" + RETURNING_SOLDIER) as Soldier
	return (
		owner > 1
		and map.wall_state(_gate_cell()).get("owner") == owner
		and soldier != null
		and soldier.owner_peer == owner
	)


func _gate_cell() -> Vector2i:
	var old_host := HostListen.read_probe_result(probe_out.get_base_dir().path_join("p0.json"))
	var gate: Array = old_host["gate"]
	return Vector2i(gate[0], gate[1])


func _state_at(index: int) -> Dictionary:
	return HostListen.read_probe_result(probe_out.get_base_dir().path_join("p%d.json" % index))


func publish_reloaded_world(main: Node) -> void:
	var soldier := main.get_node_or_null("World/Soldiers/" + RETURNING_SOLDIER) as Soldier
	if soldier == null:
		write_result({"error": "returning soldier did not load"}, true)
		return
	soldier.set_physics_process(false)
	var report := {"loaded": saved_world_state(main), "player": player_state(main)}
	write_result(report, true)
	if not await wait_for_state(func() -> bool: return _state_at(3).has("late"), WAIT_MS):
		write_result({"error": "missing fresh client"}, true)
		return
	report["late"] = saved_world_state(main)
	write_result(report, true)
	if not await _check_foreign_gate(main, report):
		return
	if not await wait_for_state(func() -> bool: return _state_at(1).has("rejoined"), WAIT_MS):
		write_result({"error": "missing returning client"}, true)
		return
	report["rejoined"] = saved_world_state(main)
	var discovery := main.get_node("Discovery") as DiscoveryPoints
	var returning: int = int(_state_at(1)["peer"])
	discovery.observe(returning, DISCOVERED_CHUNK)
	report["discovery_repaid"] = discovery.observe(returning, DISCOVERED_CHUNK)
	report["paid_chunks"] = discovery.save_found()
	write_result(report, true)
	var gate := _gate_cell()
	if not await wait_for_state(
		func() -> bool: return world_map.wall_state(gate).get("gate", false), WAIT_MS
	):
		write_result({"error": "returning owner could not open the gate"}, true)
		return
	report["opened"] = true
	write_result(report, true)
	if await wait_for_state(func() -> bool: return _state_at(4).has("observer"), WAIT_MS):
		report["observer"] = saved_world_state(main)
		write_result(report, true)


func _check_foreign_gate(main: Node, report: Dictionary) -> bool:
	var gate := _gate_cell()
	var fresh: int = _state_at(3)["peer"]
	var visitor := main.get_node_or_null("World/" + str(fresh)) as Node2D
	var gate_pos := interaction.cell_center(gate)
	if not await wait_for_state(
		func() -> bool:
			return visitor != null and visitor.position.distance_to(gate_pos) <= Interaction.REACH,
		WAIT_MS
	):
		write_result({"error": "fresh client never reached the gate"}, true)
		return false
	report["foreign_gate_ready"] = true
	write_result(report, true)
	var return_position: Vector2 = PlayerSave.position_of(_state_at(1)["before"])
	var return_cell := world_map.local_to_map(return_position)
	if not await wait_for_state(
		func() -> bool:
			return (
				_state_at(3).get("foreign_finished", false)
				and visitor.position.distance_to(return_position) > 24.0
				and not world_map.player_on_cell(return_cell)
				and not world_map.player_on_cell(return_cell + Vector2i.UP)
			),
		WAIT_MS
	):
		write_result({"error": "fresh client did not finish and leave the returning spawn"}, true)
		return false
	var state: Dictionary = world_map.wall_state(gate)
	report["foreign_refused"] = (
		int(state.get("owner", 0)) > 2147483647 and not state.get("gate", true)
	)
	write_result(report, true)
	return report["foreign_refused"]


func save_cycle_client(main: Node) -> void:
	main.get_node("PlayerSessions").key_path_override = probe_out + ".key"
	if not has_option("--late") and not has_option("--observer"):
		main.get_node("%JoinName").text = RETURNING_USERNAME
	main.get_node("World/worldMap").set_process(false)
	var chart := main.get_node("CanvasLayer1/MapChart") as MapChart
	chart.set_physics_process(false)
	var choice := {"color": "red", "emblem": "custom:0000000000081"}
	if has_option("--late"):
		choice = {"color": "unsupported", "emblem": "diamond"}
	if not await join_ready(main, choice):
		write_result({"error": "initial join did not settle"}, true)
		return
	if has_option("--late"):
		await _watch_owner_restore(main)
		return
	if has_option("--observer"):
		var returning: int = int(_state_at(1)["peer"])
		if await wait_for_state(_sees_returning_owner.bind(main, returning), WAIT_MS):
			write_result({"observer": saved_world_state(main)}, true)
		else:
			write_result({"error": "late observer did not see the returning owner"}, true)
		return
	var inventory: Inventory = main.get_node("Inventory")
	if not await wait_for_state(
		func() -> bool:
			return (
				inventory.count_of(Inventory.WOOD) == 17
				and inventory.count_of(Inventory.STONE) == 9
			),
		WAIT_MS
	):
		write_result({"error": "client did not receive the host grants"}, true)
		return
	world_map = main.get_node("World/worldMap")
	var origin: Vector2i = world_map.resolve_player_spawn()
	var cell := find_cell(
		func(at: Vector2i) -> bool:
			var offset := at - origin
			# Keep the feet and the body above them clear of later starting
			# castles while choosing a position beyond the ordinary spawn radius.
			return (
				offset.length() * world_map.tile_set.tile_size.x > SpawnFinder.SPAWN_RADIUS
				and maxi(absi(offset.x), absi(offset.y - 1)) <= StartCastle.SPAWN_KEEP
				and maxi(absi(offset.x), absi(offset.y)) <= StartCastle.SPAWN_KEEP
				and clear_player_cell(at)
				and clear_player_cell(at + Vector2i.UP)
			),
		StartCastle.SPAWN_KEEP
	)
	if cell == Vector2i.MAX:
		write_result({"error": "no client position fixture"}, true)
		return
	chart.reveal_around(world_map.resolve_player_spawn())
	chart.reveal_around(cell)
	local_player(main).position = world_map.map_to_local(cell)
	if not await wait_for_round_trip(main):
		write_result({"error": "client chart did not get a round trip"}, true)
		return
	var report := {
		"before": player_state(main),
		"before_peer": main.multiplayer.get_unique_id(),
		"charted_before": PlayerSave.capture(main)["charted"],
	}
	write_result(report, true)
	await _rejoin_after_restart(main, report)


func _rejoin_after_restart(main: Node, report: Dictionary) -> void:
	var initial_scene := main.get_instance_id()
	# Wait for the menu separately. The rejoin command follows the reload,
	# the fresh peer's gate check, and the host's clearance check.
	if not await wait_for_state(
		func() -> bool:
			return current_scene != null and current_scene.get_instance_id() != initial_scene,
		WAIT_MS
	):
		report["error"] = "original client did not return to the menu"
	elif not await wait_for_state(
		func() -> bool: return FileAccess.file_exists(probe_out + ".rejoin"), WAIT_MS * 3
	):
		report["error"] = "missing rejoin command after returning to the menu"
	if report.has("error"):
		write_result(report, true)
		return
	main = current_scene
	main.get_node("%JoinName").text = RETURNING_USERNAME
	main.get_node("PlayerSessions").key_path_override = probe_out + ".key"
	install_round_trip(main)
	main.get_node("World/worldMap").set_process(false)
	main.get_node("CanvasLayer1/MapChart").set_physics_process(false)
	if not await join_ready(main, {"color": "teal", "emblem": "crown"}):
		report["error"] = "rejoin did not settle"
	elif not await wait_for_state(
		_sees_returning_owner.bind(main, main.multiplayer.get_unique_id()), WAIT_MS
	):
		report["error"] = "rejoin did not restore owned gate and soldier"
	else:
		report["rejoined"] = saved_world_state(main)
		report["player"] = player_state(main)
		report["peer"] = main.multiplayer.get_unique_id()
		var data := PlayerSave.capture(main)
		report["charted_after"] = data["charted"]
		report["score"] = data["score"]
	write_result(report, true)

	if (
		report.has("rejoined")
		and await wait_for_state(
			func() -> bool: return FileAccess.file_exists(probe_out + ".gate"), WAIT_MS
		)
	):
		var gates := main.get_node("World/StructureRequests") as StructureRequests
		if not gates.toggle_wall_gate(_gate_cell()):
			write_result({"error": "returning client gate request did not send"}, true)


func _watch_owner_restore(main: Node) -> void:
	var local := local_player(main)
	var spawn := local.position
	var result := {
		"late": saved_world_state(main),
		"appearance":
		main.get_node("PlayerSessions").appearance_for(main.multiplayer.get_unique_id()),
		"player": player_state(main),
		"charted": PlayerSave.capture(main)["charted"],
		"peer": main.multiplayer.get_unique_id(),
	}
	write_result(result, true)
	local.position = PlayerSave.position_of(_state_at(1)["before"])
	if not await wait_for_state(
		func() -> bool: return _state_at(2).get("foreign_gate_ready", false), WAIT_MS
	):
		write_result({"error": "host did not see the fresh client at the gate"}, true)
		return
	var gates := main.get_node("World/StructureRequests") as StructureRequests
	gates.request_toggle_wall_gate.rpc_id(1, _gate_cell())
	if not await wait_for_round_trip(main):
		write_result({"error": "fresh client did not get its gate round trip"}, true)
		return
	local.position = spawn
	result["foreign_finished"] = true
	write_result(result, true)
	if await wait_for_state(
		func() -> bool: return _sees_returning_owner(main, int(_state_at(1).get("peer", 0))),
		WAIT_MS
	):
		result["live"] = saved_world_state(main)
		write_result(result, true)


func saved_world_state(main: Node) -> Dictionary:
	var digest := Digest.capture(main, clock(), true)
	var health: Array = digest["health"]
	var sessions := main.get_node("PlayerSessions")
	var buildings: Array = digest["buildings"]
	for row: Array in buildings:
		row.append(sessions.appearance_for(int(row[1])))
	return {
		"buildings": buildings,
		"production": digest["production"],
		"planks": digest["planks"],
		"walls": digest["walls"],
		"health": health.filter(func(row: Array) -> bool: return row[0] == "building"),
		"soldiers": digest["soldiers"],
	}


func player_state(main: Node) -> Dictionary:
	var data := PlayerSave.capture(main)
	return {"position": data["position"], "wood": data["wood"], "stone": data["stone"]}


func prepare_construction(main: Node) -> void:
	world_map = main.get_node("World/worldMap")
	builder = local_player(main)
	requests = main.get_node("World/StructureRequests")
	interaction = main.get_node("World/Interaction")
	for path in ["TowerCapture", "Soldiers", "TowerGuns", "Mobs"]:
		main.get_node("World/" + path).set_physics_process(false)
	if has_option("--save-cycle"):
		main.get_node("Discovery").set_physics_process(false)
		main.get_node("World/LandScore").set_physics_process(false)
	world_map.set_process(false)


func fund_construction(main: Node) -> void:
	var inventory: Inventory = main.get_node("Inventory")
	inventory.add(Inventory.WOOD, 500)
	inventory.add(Inventory.STONE, 500)


func stage_features(main: Node) -> String:
	prepare_construction(main)
	fund_construction(main)
	var inventory: Inventory = main.get_node("Inventory")
	var build_error := stage_construction(main)
	if not build_error.is_empty():
		return build_error

	var wood := inventory.count_of(Inventory.WOOD)
	var stone := inventory.count_of(Inventory.STONE)
	world_map.mine_production.advance(60.0)
	world_map.sawmill_production.advance(60.0)
	if inventory.count_of(Inventory.WOOD) <= wood or inventory.count_of(Inventory.STONE) <= stone:
		return "production delivery"
	if not stage_cuts():
		return "tree or bush cut"
	var regen_timer := builder.get_node("regen_timer") as Timer
	if has_option("--regen-after-publication"):
		# Deliver the next timeout explicitly after publishing the damaged state.
		regen_timer.paused = true
	# Keep the staged health stable until the late peer captures its state.
	regen_timer.stop()
	var player_health: PlayerHealth = builder.health
	if not player_health.take_damage(1):
		return "player health"
	Tuning.set_value(&"building.castle_wood", 39)
	return "" if clock().seek_phase("night") else "night clock"


func stage_cuts() -> bool:
	var tree := find_cell(func(cell: Vector2i) -> bool: return world_map.has_tree(cell, true))
	var bush := find_cell(
		func(cell: Vector2i) -> bool: return world_map.predict_cell(cell)[1] == TileCatalog.BUSH
	)
	for cell in [tree, bush]:
		if cell == Vector2i.MAX or interaction.host_cut(cell) == null:
			return false
	# Keep a nonzero, deterministic age in the snapshot.
	world_map.play_time += 5.0
	return true


func stage_construction(main: Node, with_capture := true) -> String:
	for kind in [
		BuildCosts.TOWER,
		BuildCosts.WALL_BLOCK,
		BuildCosts.PLANK,
		BuildCosts.MINE,
		BuildCosts.SAWMILL,
		BuildCosts.BARRACKS,
	]:
		var cell := place(kind)
		if cell == Vector2i.MAX:
			return "placement " + kind
		if (
			kind == BuildCosts.TOWER
			and not exercise_tower(main, main.get_node("World/TowerCapture"), cell, with_capture)
		):
			return "tower health or flag capture"
		if kind == BuildCosts.WALL_BLOCK and not requests.host_damage_wall(cell):
			return "wall damage"
		if kind == BuildCosts.BARRACKS and not train_soldier(main.get_node("World/Soldiers"), cell):
			return "soldier training or order"
	return ""


func train_soldier(soldiers: SoldierRequests, cell: Vector2i) -> bool:
	builder.global_position = interaction.cell_center(cell)
	if not soldiers.host_train(1, cell):
		return false
	soldiers.advance(60.0)
	return soldiers.soldiers().size() == 1 and soldiers.host_set_order(1, "hold")


func place(kind: StringName) -> Vector2i:
	var placer := ConstructionPlacer.new(world_map)
	var cell := find_cell(
		func(at: Vector2i) -> bool: return placer.can_place_geometry(kind, [at]).is_empty()
	)
	if cell == Vector2i.MAX:
		printerr("late join no site for ", kind, " near ", world_map.resolve_player_spawn())
		return cell
	builder.global_position = interaction.cell_center(cell + Vector2i(0, 4))
	var applied := (
		interaction.host_place_planks([cell], 1)
		if kind == BuildCosts.PLANK
		else requests.host_place(kind, [cell], 1)
	)
	if not applied:
		printerr(
			"late join placement refused ",
			kind,
			" at ",
			cell,
			": ",
			placer.can_place_geometry(kind, [cell])
		)
	return cell if applied else Vector2i.MAX


func clear_player_cell(cell: Vector2i) -> bool:
	return (
		world_map.predicted_clear(cell)
		and world_map.structure_placement_at(cell).is_empty()
		and not world_map.has_wall(cell)
	)


func find_cell(predicate: Callable, max_radius := 64) -> Vector2i:
	var origin: Vector2i = world_map.resolve_player_spawn()
	for radius in range(1, max_radius + 1):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := origin + Vector2i(x, y)
				if predicate.call(cell):
					return cell
	return Vector2i.MAX


func exercise_tower(main: Node, capture: TowerCapture, cell: Vector2i, with_capture: bool) -> bool:
	var id: int = world_map.structure_placement_at(cell)["id"]
	var peer: int = main.multiplayer.get_peers()[0]
	var health: BuildingHealth = main.get_node("World/BuildingHealth")
	if not health.host_damage(id, 3, peer):
		return false
	if not with_capture:
		return true
	var visitor := main.get_node("World/" + str(peer)) as Node2D
	var old_position := visitor.global_position
	var flag: Vector2i = cell + Vector2i.UP
	var old_builder := builder.global_position
	builder.global_position = interaction.cell_center(flag + Vector2i(4, 0))
	visitor.global_position = interaction.cell_center(flag)
	var changed := capture.tick(1.0)
	visitor.global_position = old_position
	builder.global_position = old_builder
	return changed


func clock() -> Node:
	return root.get_node("DayNight")


func publish_state(main: Node) -> void:
	var report := {"state": Digest.capture(main, clock()), "clock": clock().elapsed}
	write_result(report, true)
	if main.multiplayer.is_server() and has_option("--regen-after-publication"):
		var regen_timer := builder.get_node("regen_timer") as Timer
		if not regen_timer.is_stopped():
			regen_timer.timeout.emit()
		report["regen_attempted"] = true
		write_result(report, true)
