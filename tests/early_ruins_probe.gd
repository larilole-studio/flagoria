extends "res://tests/helpers/probe_base.gd"

const Fixture := preload("res://tests/helpers/ruin_fixture.gd")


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
	if _owner(map) != 0:
		write_result({"error": "neutral ruin missing from fresh host"}, true)
		return
	write_result({"ready": true, "owner": 0}, true)
	host_listening()
	var budget := WaitBudget.new(32000)
	while game_active(main, budget):
		if snapshot_due(main):
			write_result({"ready": true, "owner": _owner(map), "peers": peer_positions(main)}, true)
		await process_frame


func _client(main: Node) -> void:
	await join_game(main)
	var map: TileMap = main.get_node("World/worldMap")
	if not await wait_for_state(
		func() -> bool: return _owner(map) == 0 and local_player(main) != null, 12000
	):
		write_result({"error": "joiner did not receive the neutral castle and player"}, true)
		return
	var actor := local_player(main)
	var peer := int(str(actor.name))
	actor.set_physics_process(false)
	var stand := map.to_global(map.map_to_local(Fixture.OUTSIDE))
	if not await wait_for_state(
		func() -> bool:
			actor.global_position = stand
			return host_sees_position(str(peer), stand),
		6500
	):
		write_result({"error": "host did not confirm the joiner's gate approach"}, true)
		return
	if not await wait_for_state(func() -> bool: return _owner(map) == peer, 12000):
		write_result({"error": "joiner did not receive the host's claim"}, true)
		return
	write_result({"peer": peer, "owner": _owner(map), "saw_neutral": true}, true)


func _owner(map: TileMap) -> int:
	return int(map.structure_placement_at(Fixture.GATE).get("owner", -1))
