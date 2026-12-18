extends "res://tests/helpers/probe_base.gd"
## A connected builder submits a tower request over a free-standing palisade.


func _run() -> void:
	var hosting := has_option("--host")
	var main := await open_game(hosting)
	if main == null:
		quit(1)
		return
	install_round_trip(main)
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
	var map: TileMap = main.get_node("World/worldMap")
	var anchor := _find_site(map)
	if anchor == Vector2i.MAX:
		write_result({"error": "no clear tower site"}, true)
		return
	var wall: Array[Vector2i] = [anchor + Vector2i.UP]
	if not map.place_wall_cells(wall, 1):
		write_result({"error": "no palisade fixture"}, true)
		return
	host_listening()
	var budget := WaitBudget.new(30000)
	while game_active(main, budget):
		if snapshot_due(main):
			write_result(
				{
					"anchor": [anchor.x, anchor.y],
					"peers": peer_positions(main),
					"empty": map.structure_placement_at(anchor).is_empty(),
					"tick": Time.get_ticks_msec(),
				}
			)
		await process_frame


func _find_site(map: TileMap) -> Vector2i:
	var spawn: Vector2i = map.resolve_player_spawn()
	var tower := StructurePlacer.load_named(DefenseStats.WOOD)
	for y in range(4, 21):
		for x in range(-10, 11):
			var cell := spawn + Vector2i(x, y)
			if (
				map.predicted_clear(cell + Vector2i.DOWN * 3)
				and map.can_place_structure(tower, cell).is_empty()
			):
				return cell
	return Vector2i.MAX


func _client(main: Node) -> void:
	await join_game(main)
	# The join map applies the server's spawn pose even if the body already exists.
	if not await wait_for_state(
		func() -> bool: return main.world_params != null and local_player(main) != null, 12000
	):
		write_result({"error": "client map or body missing"}, true)
		return
	var map: TileMap = main.get_node("World/worldMap")
	var site: Array = host_snapshot().get("anchor", [])
	if site.size() != 2:
		write_result({"error": "missing host fixture"}, true)
		return
	var anchor := Vector2i(site[0], site[1])
	var stand := map.to_global(map.map_to_local(anchor + Vector2i.DOWN * 3))
	var actor := local_player(main)
	actor.set_physics_process(false)
	actor.global_position = stand
	if not await wait_for_state(host_sees_position.bind(str(actor.name), stand), 6000):
		write_result({"error": "valid client pose did not reach host"}, true)
		return
	var inventory: Inventory = main.get_node("Inventory")
	await fund_fixture(main, Vector2i(500, 0))
	var requests: StructureRequests = main.get_node("World/StructureRequests")
	if not requests.place(BuildCosts.TOWER, [anchor]) or not await wait_for_round_trip(main):
		write_result({"error": "tower request did not reach host"}, true)
		return
	var tick: int = host_snapshot().get("tick", 0)
	if not await wait_for_state(func() -> bool: return host_snapshot().get("tick", 0) > tick, 5000):
		write_result({"error": "missing host state after request"}, true)
		return
	write_result(
		{
			"host_empty": host_snapshot().get("empty"),
			"empty": map.structure_placement_at(anchor).is_empty(),
			"wood": inventory.count_of(Inventory.WOOD)
		},
		true
	)
