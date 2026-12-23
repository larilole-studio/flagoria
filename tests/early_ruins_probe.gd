extends "res://tests/helpers/probe_base.gd"

const Fixture := preload("res://tests/helpers/ruin_fixture.gd")
const Sites := preload("res://Scripts/world/ruined_sites.gd")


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
	if main.setup_server(Fixture.params(), probe_port, true, null, true) != OK:
		write_result({"error": "fresh host failed"}, true)
		return
	var map: TileMap = main.get_node("World/worldMap")
	var group := has_option("--citadel")
	var site := Fixture.nearest_citadel(map) if group else {"castle": Fixture.GATE}
	if site.is_empty() or _owner(map, site.castle) != 0:
		write_result({"error": "neutral ruin missing from fresh host"}, true)
		return
	if group:
		main.add_player(1)
		map.damage_wall_cell(site.gate)
	host_listening()
	var budget := WaitBudget.new(38000)
	var contested := false
	while game_active(main, budget):
		if group and not contested:
			contested = _contest(main, map, site.castle)
		if snapshot_due(main):
			var state := _snapshot(map, site)
			state.merge({"ready": true, "peers": peer_positions(main), "contested": contested})
			write_result(state, true)
		await process_frame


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
	if started.has("gate"):
		site["gate"] = WorldSave.parse_cell(started.gate)
		site["tower"] = WorldSave.parse_cell(started.tower)
	await join_game(main)
	var map: TileMap = main.get_node("World/worldMap")
	if has_option("--observe"):
		var winner := int(option("--observe"))
		if await wait_for_state(_received.bind(map, site, winner), 12000):
			write_result(_snapshot(map, site), true)
		else:
			write_result({"error": "late joiner missed the claimed castle"}, true)
		return
	if not await wait_for_state(
		func() -> bool: return _received(map, site, 0) and local_player(main) != null, 12000
	):
		write_result({"error": "joiner did not receive the neutral state and player"}, true)
		return
	await _claim(main, map, site)


func _claim(main: Node, map: TileMap, site: Dictionary) -> void:
	var actor := local_player(main)
	var peer := int(str(actor.name))
	actor.set_physics_process(false)
	var stand := map.to_global(map.map_to_local(site.castle + Vector2i.DOWN))
	if not await wait_for_state(
		func() -> bool:
			actor.global_position = stand
			return host_sees_position(str(peer), stand),
		6500
	):
		write_result({"error": "host did not confirm the joiner's gate approach"}, true)
		return
	if not await wait_for_state(func() -> bool: return _owner(map, site.castle) == peer, 14000):
		write_result({"error": "joiner did not receive the host's claim"}, true)
		return
	var state := _snapshot(map, site)
	state.merge({"peer": peer, "saw_neutral": true})
	write_result(state, true)
	await wait_for_state(func() -> bool: return FileAccess.file_exists(probe_out + ".stop"), 24000)


func _snapshot(map: TileMap, site: Dictionary) -> Dictionary:
	var result := {"owner": _owner(map, site.castle), "castle": WorldSave.cell_key(site.castle)}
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
				}
			)
		)
	return result


func _received(map: TileMap, site: Dictionary, owner: int) -> bool:
	var state := _snapshot(map, site)
	return (
		state.owner == owner
		and (
			not site.has("gate")
			or (state.group == [owner, owner, 8, true] and state.pending == (owner == 0))
		)
	)


func _owner(map: TileMap, cell: Vector2i) -> int:
	return int(map.structure_placement_at(cell).get("owner", -1))
