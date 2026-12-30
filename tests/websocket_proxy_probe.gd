extends "res://tests/helpers/probe_base.gd"

var _walking := ""
var _wall_targets: Array[Vector2i] = []


func _run() -> void:
	var dedicated := has_option("--dedicated")
	var main = await open_game(dedicated)
	if main == null:
		quit(1)
		return
	if dedicated:
		OS.set_environment("FLAGORIA_SERVER_TRANSPORT", "websocket")
		OS.set_environment("FLAGORIA_WEBSOCKET_BIND", "127.0.0.1")
		if host_dedicated(main, _seeded_params()) != OK:
			quit(1)
			return
		host_listening()
	else:
		main.get_node("PlayerSessions").key_path_override = option("--profile")
		main.get_node("%JoinName").text = option("--name")
		main.address_entry.text = "ws://127.0.0.1:%d" % probe_port
		await join_game(main)
	var id: int = main.multiplayer.get_unique_id()
	var budget := WaitBudget.new(90000)
	var wall_path := probe_out.get_base_dir().path_join("wall-target")
	while game_active(main, budget):
		if FileAccess.file_exists(probe_out + ".leave"):
			main.quit_game()
			return
		var own := local_player(main) as CharacterBody2D
		if own != null:
			_walk()
			if FileAccess.file_exists(probe_out + ".build"):
				var count := FileAccess.get_file_as_string(probe_out + ".build").to_int()
				DirAccess.remove_absolute(probe_out + ".build")
				await _build_walls(main, own, wall_path, count)
		if snapshot_due(main):
			_snapshot(main, own, id, wall_path)
		await process_frame
	finish(main, func() -> void: _snapshot(main, local_player(main), id, wall_path))


func _seeded_params() -> MapGenParams:
	var params: MapGenParams = root.get_node("MapGen").params.duplicate_params()
	params.altitude_seed = 11
	params.moisture_seed = 11
	params.temperature_seed = 11
	params.items_seed = 11
	params.biome_seed = 11
	params.starting_players = 2
	return params


func _walk() -> void:
	var path := probe_out + ".walk"
	var action := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	if action != _walking:
		if not _walking.is_empty():
			Input.action_release(_walking)
		_walking = action
		if not _walking.is_empty():
			Input.action_press(_walking)


func _build_walls(main: Node, own: Node2D, wall_path: String, count: int) -> void:
	if not await fund_fixture(main, Vector2i(4 * count, 0)):
		return
	var map := main.get_node("World/worldMap") as TileMap
	var origin := map.local_to_map(map.to_local(own.global_position))
	var placer := ConstructionPlacer.new(map)
	var requests := main.get_node("World/StructureRequests") as StructureRequests
	var cells: Array[Vector2i] = []
	for distance in [2, 3]:
		for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var cell: Vector2i = origin + distance * direction
			if placer.can_place_geometry(BuildCosts.WALL_BLOCK, [cell]).is_empty():
				cells.append(cell)
			if cells.size() == count:
				break
		if cells.size() == count:
			break
	if cells.size() != count:
		return
	for cell in cells:
		if not requests.place(BuildCosts.WALL_BLOCK, [cell]):
			return
	var file := FileAccess.open(wall_path + ".tmp", FileAccess.WRITE)
	if file:
		file.store_var(cells)
		file.close()
		DirAccess.rename_absolute(wall_path + ".tmp", wall_path)


func _snapshot(main: Node, own: Node2D, id: int, wall_path: String) -> void:
	var map := main.get_node("World/worldMap") as TileMap
	var players := peer_positions(main)
	var homes := {}
	for entry: Dictionary in map.placed_structures().values():
		var owner := str(entry.get("home_owner", 0))
		if players.has(owner):
			var gate: Vector2i = entry.anchor + StartCastle.GATE_FRONT
			var point := map.map_to_local(gate)
			homes[owner] = [point.x, point.y]
	if _wall_targets.is_empty() and FileAccess.file_exists(wall_path):
		var file := FileAccess.open(wall_path, FileAccess.READ)
		if file:
			_wall_targets.assign(file.get_var())
	var walls: Array = []
	for cell in _wall_targets:
		if map.has_wall(cell):
			walls.append([cell.x, cell.y])
	var player := own as CharacterBody2D
	write_result(
		{
			"id": str(id),
			"players": players,
			"homes": homes,
			"in_game":
			player != null and main.world_params != null and main.get_node("CanvasLayer1").visible,
			"motion_stopped":
			player != null and _walking.is_empty() and player.velocity == Vector2.ZERO,
			"built_walls": walls,
		},
		true
	)
