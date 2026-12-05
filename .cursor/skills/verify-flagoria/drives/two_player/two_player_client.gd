extends "res://.cursor/skills/verify-flagoria/drives/two_player/two_player_host.gd"
## Client half of the two-launch Host/Join drive. Start it a few seconds after
## drives/two_player/two_player_host.gd: it enters localhost as the address, clicks
## Join, and waits for both players and the first terrain at the join spawn.


func run() -> void:
	if change_scene_to_file(MAIN) != OK:
		_fail("cannot load " + MAIN)
		return
	if not await wait_until(
		func() -> bool: return current_scene != null and current_scene.has_node(JOIN_BUTTON),
		START_TIMEOUT_S
	):
		_fail("no " + JOIN_BUTTON)
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	await click(MULTIPLAYER_BUTTON)
	step("join")
	current_scene.address_entry.text = "localhost"
	await _enter_text(MULTIPLAYER_VIEW + "/JoinName", "River")
	await click(JOIN_BUTTON)
	var joined := await wait_until(_joined_with_terrain, JOIN_TIMEOUT_S)
	print_world("client")
	var names_ok := joined and await check_scores("River", "Grove")
	await snapshot("client-scores")
	if joined:
		await create_timer(3.0).timeout
	done(names_ok)


func _joined_with_terrain() -> bool:
	if players().size() < 2 or current_scene.world_params == null:
		return false
	if current_scene.get_node("PlayerSessions").name_for(1) != "Grove":
		return false
	var local := hero()
	var world := current_scene.get_node("World/worldMap") as TileMap
	if local == null:
		return false
	var cell := world.local_to_map(world.to_local(local.global_position))
	return world.get_cell_source_id(0, cell) >= 0
