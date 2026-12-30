extends "res://tests/helpers/probe_base.gd"

const PeerWorldFixture := preload("res://tests/helpers/peer_world_fixture.gd")

const Fixture := preload("res://tests/helpers/ruin_fixture.gd")
const Sites := preload("res://Scripts/world/ruined_sites.gd")
const FINISH_FUNDS := Vector2i(80, 60)


func _run() -> void:
	var hosting := has_option("--host")
	var main := await open_game(hosting)
	if main == null:
		quit(1)
		return
	if hosting:
		await _host(main)
	else:
		await _client(main)
	quit()


func _host(main: Node) -> void:
	var foundation := has_option("--foundation")
	var group := has_option("--citadel")
	var seed_value := Fixture.OCCUPIED_SEED if group else (44 if foundation else 43)
	var params := Fixture.params(seed_value)
	if PeerWorldFixture.open(main, params, probe_port, null, true) != OK:
		write_result({"error": "fresh host failed"}, true)
		return
	var map: TileMap = main.get_node("World/worldMap")
	var site := Fixture.nearest_citadel(map) if group else {"castle": Fixture.GATE}
	if foundation:
		var placement := Fixture.nearest_foundation(map)
		site = {} if placement.is_empty() else {"castle": placement.anchor, "foundation": true}
	var expected := "castle_foundation" if foundation else "castle"
	if (
		site.is_empty()
		or _owner(map, site.castle) != 0
		or map.structure_placement_at(site.castle).get("name") != expected
	):
		write_result({"error": "expected neutral ruin variant missing from fresh host"}, true)
		return
	if group:
		main.add_player(1)
		map.damage_wall_cell(site.gate)
	host_listening()
	# The runner can wait 47 seconds for the claimant and late joiner.
	# Its stop marker normally ends the session.
	var budget := WaitBudget.new(60000)
	var contested := false
	var garrison_blocked := false
	var funded := 0
	var inventory: Inventory = main.get_node("Inventory")
	while game_active(main, budget):
		if foundation and funded == 0:
			var peers := main.multiplayer.get_peers()
			if not peers.is_empty():
				funded = peers[0]
				inventory.set_peer_balance(funded, FINISH_FUNDS)
		if group and not contested:
			var capture: TowerCapture = main.get_node("World/TowerCapture")
			var flag := map.to_global(map.map_to_local(site.castle))
			if not capture.sides_near(flag, null, false).is_empty():
				if not garrison_blocked:
					garrison_blocked = _clear_host_garrison(main, capture, site.castle)
				contested = _contest(main, map, site.castle)
		if snapshot_due(main):
			var state := _snapshot(map, site)
			state.merge({"ready": true, "peers": peer_positions(main), "contested": contested})
			state["garrison_blocked"] = garrison_blocked
			if foundation:
				var charges := inventory.issued_charges(funded)
				state["charged"] = [charges.x, charges.y]
			write_result(state, true)
		await process_frame


func _clear_host_garrison(main: Node, capture: TowerCapture, castle: Vector2i) -> bool:
	var soldiers := Fixture.living_defenders(main.get_node("World/Soldiers"), castle)
	if soldiers.is_empty():
		return false
	var map: TileMap = main.get_node("World/worldMap")
	var id: int = map.structure_placement_at(castle).id
	capture.tick(TowerCapture.CAPTURE_TIME + 1.0)
	var denied := _owner(map, castle) == 0 and not capture.progress.has(id)
	for soldier: Soldier in soldiers:
		soldier.take_hit(1, soldier.hp)
	return denied


func _contest(main: Node, map: TileMap, castle: Vector2i) -> bool:
	var capture := main.get_node("World/TowerCapture") as TowerCapture
	var flag := map.to_global(map.map_to_local(castle))
	if capture.sides_near(flag, null, false).is_empty():
		return false
	var host := local_player(main)
	host.global_position = flag + Vector2(6, 16)
	capture.tick(TowerCapture.CAPTURE_TIME + 1.0)
	host.global_position = map.to_global(map.map_to_local(Fixture.HOME + Vector2i.DOWN))
	return _owner(map, castle) == 0


func _client(main: Node) -> void:
	var started := host_snapshot()
	var castle: Vector2i = WorldSave.parse_cell(started.castle)
	var site := {"castle": castle}
	if started.get("foundation", false):
		site["foundation"] = true
	if started.has("gate"):
		site["gate"] = WorldSave.parse_cell(started.gate)
		site["tower"] = WorldSave.parse_cell(started.tower)
	await join_game(main)
	if not is_instance_valid(main) or not main.is_inside_tree():
		write_result({"error": "game scene closed during join"}, true)
		return
	var map: TileMap = main.get_node("World/worldMap")
	if has_option("--observe"):
		var winner := int(option("--observe"))
		var expected := "castle" if site.has("foundation") else ""
		var budget := WaitBudget.new(12000)
		while game_active(main, budget):
			if _received(map, site, winner, expected):
				write_result(_snapshot(map, site), true)
				return
			await process_frame
		var error := "late joiner missed the claimed castle"
		if not is_instance_valid(main) or not main.is_inside_tree():
			error = "late joiner lost the game scene before receiving the claimed castle"
		write_result({"error": error}, true)
		return
	if not await wait_for_state(
		func() -> bool:
			var expected := "castle_foundation" if site.has("foundation") else ""
			return (
				_received(map, site, 0, expected)
				and local_player(main) != null
				and (not site.has("gate") or _saw_garrison(map, site.castle))
			),
		12000
	):
		write_result({"error": "joiner did not receive the neutral state and player"}, true)
		return
	var chart: MapChart = main.get_node("CanvasLayer1/MapChart")
	site["saw_neutral_marker"] = chart.castle_markers().get(castle) == 0
	await _claim(main, map, site)


func _claim(main: Node, map: TileMap, site: Dictionary) -> void:
	var actor := local_player(main)
	var peer := int(str(actor.name))
	actor.set_physics_process(false)
	var offset := Vector2(0, 6) if site.has("foundation") else Vector2.ZERO
	var stand := map.to_global(map.map_to_local(site.castle + Vector2i.DOWN)) + offset
	if not await wait_for_state(
		func() -> bool:
			actor.global_position = stand
			return host_sees_position(str(peer), stand),
		6500
	):
		write_result({"error": "host did not confirm the joiner's gate approach"}, true)
		return
	if not await wait_for_state(func() -> bool: return _received(map, site, peer), 14000):
		write_result({"error": "joiner did not receive the host's claim"}, true)
		return
	var state := {
		"peer": peer,
		"saw_neutral": site.get("saw_neutral_marker", false),
		"saw_garrison": site.has("gate"),
	}
	if site.has("foundation"):
		var inventory: Inventory = main.get_node("Inventory")
		inventory.restore_balance(FINISH_FUNDS)
		var requests: FoundationRequests = main.get_node("World/FoundationRequests")
		var refusals: Array[String] = []
		requests.foundation_refused.connect(
			func(_anchor: Vector2i, reason: String) -> void: refusals.append(reason)
		)
		requests.finish_foundation(site.castle)
		requests.finish_foundation(site.castle)
		if not await wait_for_state(_received.bind(map, site, peer, "castle"), 6500):
			write_result(
				{"error": "joiner did not receive the finished castle", "refusals": refusals}, true
			)
			return
		var balance := BuildCosts.balance(inventory)
		state["balance"] = [balance.x, balance.y]
	state.merge(_snapshot(map, site))
	write_result(state, true)
	await wait_for_state(func() -> bool: return FileAccess.file_exists(probe_out + ".stop"), 24000)


func _snapshot(map: TileMap, site: Dictionary) -> Dictionary:
	var chart: MapChart = map.get_node("../../CanvasLayer1/MapChart")
	var result := {
		"owner": _owner(map, site.castle),
		"castle": WorldSave.cell_key(site.castle),
		"marker_owner": chart.castle_markers().get(site.castle, -99),
	}
	if site.has("foundation"):
		var placement: Dictionary = map.structure_placement_at(site.castle)
		(
			result
			. merge(
				{
					"foundation": true,
					"name": placement.get("name", ""),
					"id": placement.get("id", 0),
					"rotation": placement.get("rotation", 0),
					"start_castle": placement.get("start_castle", false),
				}
			)
		)
	if site.has("gate"):
		var tower: Vector2i = site.tower if site.has("tower") else site.towers[0]
		var wall: Dictionary = map.wall_state(site.gate)
		var castle: Dictionary = map.structure_placement_at(site.castle)
		(
			result
			. merge(
				{
					"tower": WorldSave.cell_key(tower),
					"gate": WorldSave.cell_key(site.gate),
					"group":
					[
						_owner(map, tower),
						wall.get("owner", -1),
						map.wall_hp(site.gate),
						wall.get("gate", false)
					],
					"pending": Sites.for_map(map).is_pending_castle(int(castle.get("id", 0))),
					"occupied": chart.occupied_ruin_markers().has(site.castle),
					"defenders":
					Fixture.living_defenders(map.get_node("../Soldiers"), site.castle).size(),
				}
			)
		)
	return result


func _received(map: TileMap, site: Dictionary, owner: int, expected := "") -> bool:
	var state := _snapshot(map, site)
	return (
		state.owner == owner
		and (expected.is_empty() or state.get("name") == expected)
		and (
			not site.has("gate")
			or (
				state.group == [owner, owner, 27, true]
				and state.pending == (owner == 0)
				and (owner == 0 or (not state.occupied and state.defenders == 0))
			)
		)
	)


func _owner(map: TileMap, cell: Vector2i) -> int:
	return int(map.structure_placement_at(cell).get("owner", -1))


func _saw_garrison(map: TileMap, castle: Vector2i) -> bool:
	var chart: MapChart = map.get_node("../../CanvasLayer1/MapChart")
	return (
		chart.occupied_ruin_markers().has(castle)
		and Fixture.living_defenders(map.get_node("../Soldiers"), castle).size() == 2
	)
