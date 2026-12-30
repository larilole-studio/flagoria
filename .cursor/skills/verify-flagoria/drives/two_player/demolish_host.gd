## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"


func host_from_menu() -> void:
	await super.host_from_menu()
	_listen_for_fixture_players(int(OS.get_environment("FLAGORIA_DEMOLISH_PORT")))


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	step("wait for the remote builder's tower")
	if not await wait_until(func() -> bool: return not remote_tower(map).is_empty(), 45.0):
		_fail("demolish host: client tower did not arrive")
		return
	var footprint: Array = remote_tower(map)["cells"]
	step("wait for the client to clear the tower on the host")
	var cleared := await wait_until(
		func() -> bool:
			return footprint.all(
				func(cell: Vector2i) -> bool: return map.structure_placement_at(cell).is_empty()
			),
		25.0
	)
	if cleared:
		await wait_until(func() -> bool: return get_multiplayer().get_peers().is_empty(), 10.0)
	done(cleared)


func remote_tower(map: TileMap) -> Dictionary:
	for placement: Dictionary in map.placed_structures().values():
		if placement["name"] == "tower_wood" and int(placement["owner"]) > 1:
			return map.structure_placement_at(placement["anchor"])
	return {}
