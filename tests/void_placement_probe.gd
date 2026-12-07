extends "res://tests/helpers/probe_base.gd"
## A client requests a tower within reach on a void tile and submits that tile as its own pose.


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
	var error := host_saved_game(main, option("--save"))
	if not error.is_empty():
		write_result({"error": error}, true)
		return
	install_round_trip(main)
	var map: TileMap = main.get_node("World/worldMap")
	var shore := _find_shore(map)
	if shore.is_empty():
		write_result({"error": "no land and void fixture within reach"}, true)
		return
	host_listening()
	var budget := WaitBudget.new(30000)
	var cell: Vector2i = shore[1]
	while game_active(main, budget):
		if snapshot_due(main):
			write_result(
				{
					"shore": [[shore[0].x, shore[0].y], [cell.x, cell.y]],
					"peers": peer_positions(main),
					"empty": map.structure_placement_at(cell).is_empty(),
				}
			)
		await process_frame


func _client(main: Node) -> void:
	install_round_trip(main)
	await join_game(main)
	# The join map applies the server's spawn pose even if the body already exists.
	if not await wait_for_state(
		func() -> bool: return main.world_params != null and local_player(main) != null, 12000
	):
		write_result({"error": "client map or body missing"}, true)
		return
	var map: TileMap = main.get_node("World/worldMap")
	var actor := local_player(main)
	var shore: Array = host_snapshot().get("shore", [])
	if shore.size() != 2:
		write_result({"error": "missing shore snapshot"}, true)
		return
	var land := Vector2i(shore[0][0], shore[0][1])
	var sea := Vector2i(shore[1][0], shore[1][1])
	var safe := map.to_global(map.map_to_local(land))
	var unsafe := map.to_global(map.map_to_local(sea))
	actor.set_physics_process(false)
	actor.global_position = safe
	if not await wait_for_state(host_sees_position.bind(str(actor.name), safe), 6000):
		write_result({"error": "valid client pose did not reach host"}, true)
		return
	var inventory: Inventory = main.get_node("Inventory")
	inventory.add(Inventory.WOOD, 500)
	inventory.add(Inventory.STONE, 500)
	var buildings: StructureRequests = main.get_node("World/StructureRequests")
	if not buildings.place(BuildCosts.TOWER, [sea]) or not await wait_for_round_trip(main):
		write_result({"error": "in-range client placement request did not reach host"}, true)
		return
	var unplaced: bool = map.structure_placement_at(sea).is_empty() and host_snapshot().get("empty")
	actor.global_position = unsafe
	var corrected := await wait_for_state(
		func() -> bool: return actor.global_position.is_equal_approx(safe), 6000
	)
	write_result(
		{
			"corrected": corrected and host_sees_position(str(actor.name), safe),
			"no_placement": unplaced and inventory.count_of(Inventory.WOOD) == 500,
		},
		true
	)


func _find_shore(map: TileMap) -> Array[Vector2i]:
	var spawn: Vector2i = map.resolve_player_spawn()
	for y in range(-20, 21):
		for x in range(-20, 21):
			var cell := spawn + Vector2i(x, y)
			if not map.predicted_clear(cell):
				continue
			for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP]:
				if map.is_open_sea(cell + direction):
					return [cell, cell + direction]
	return []
