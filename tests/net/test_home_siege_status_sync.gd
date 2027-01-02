extends "res://tests/helpers/test_helpers.gd"

const OwnedState := preload("res://Scripts/net/owned_state.gd")
const HOME := Vector2i(18, 24)
const DORMANT := OwnedState.FIRST_DORMANT_OWNER


func _test_home_siege_status_sync() -> int:
	var port := _free_udp_port()
	var host_peer := ENetMultiplayerPeer.new()
	if port == 0 or host_peer.create_server(port, 1) != OK:
		return 1
	var host := mount_main_scene()
	var joiner := mount_main_scene()
	var server := SceneMultiplayer.new()
	var client := SceneMultiplayer.new()
	set_multiplayer(server, host.get_path())
	set_multiplayer(client, joiner.get_path())
	server.multiplayer_peer = host_peer
	var host_sieges: SiegeWindows = host.get_node("World/SiegeWindows")
	var replicated: SiegeWindows = joiner.get_node("World/SiegeWindows")
	var map: TileMap = host.get_node("World/worldMap")
	map.apply_map_params(_spawn_params(11, 0.0))
	map.replace_structures([["castle", 1, HOME, 0, 1, true]])
	var health: BuildingHealth = host.get_node("World/BuildingHealth")
	var passed := health.host_damage(1, 1, 2)
	OwnedState.rebind_world(host.get_node("World"), 1, DORMANT)
	passed = host_sieges.perimeter_damage(DORMANT, HOME + Vector2i.DOWN, 3, 10) == 3 and passed
	server.peer_connected.connect(host_sieges.sync_to_peer)

	passed = await _connect_and_wait(client, port, replicated, 9) and passed
	passed = replicated.remaining(HOME) > 0.0 and passed
	host_sieges.perimeter_damage(DORMANT, HOME + Vector2i.DOWN, 2, 10)
	passed = (
		await wait_until(func() -> bool: return replicated.raid_damage_left(DORMANT) == 7, 3000)
		and passed
	)
	host_sieges.close(HOME)
	host_sieges.resume_owner(DORMANT)
	passed = (
		await wait_until(
			func() -> bool:
				return replicated.raid_damage_left(DORMANT) == 12 and not replicated.is_active(HOME),
			3000
		)
		and passed
	)

	if client.multiplayer_peer != null:
		client.multiplayer_peer.close()
	client.multiplayer_peer = OfflineMultiplayerPeer.new()
	passed = await wait_until(func() -> bool: return server.get_peers().is_empty(), 3000) and passed
	host_sieges.perimeter_damage(DORMANT, HOME + Vector2i.DOWN, 4, 10)
	passed = await _connect_and_wait(client, port, replicated, 8) and passed
	if client.multiplayer_peer != null:
		client.multiplayer_peer.close()
	host_peer.close()
	set_multiplayer(null, joiner.get_path())
	set_multiplayer(null, host.get_path())
	joiner.queue_free()
	host.queue_free()
	await process_frame
	if not passed:
		printerr("FAIL home siege state: joining, live update, reset or reconnect")
	return 0 if passed else 1


func _connect_and_wait(
	client: SceneMultiplayer, port: int, replica: SiegeWindows, left: int
) -> bool:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client("127.0.0.1", port) != OK:
		return false
	client.multiplayer_peer = peer
	return await wait_until(func() -> bool: return replica.raid_damage_left(DORMANT) == left, 3000)
