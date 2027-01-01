extends "res://tests/helpers/test_helpers.gd"

const DedicatedWorld := preload("res://Scripts/net/dedicated_server.gd")
const PROFILE := "seat player"
const HOLD_SECONDS := 10


func _test_seat_reservations_use_match_time() -> int:
	print("-- test_seat_reservations_use_match_time")
	var clock := root.get_node("DayNight")
	var saved_match_seconds: float = clock.match_seconds
	var path := "user://test-seat-reservations-%d.save" % OS.get_process_id()
	var port := _free_udp_port()
	var host := _mount_seat_scene()
	var client := _mount_seat_scene()
	var returning := _mount_seat_scene()
	var params := _spawn_params(2201, 0.003)
	params.starting_players = 2
	var ok := (
		port != 0
		and DedicatedWorld.open_world(host, params, port, null, true, false, "", HOLD_SECONDS) == OK
	)
	if ok:
		ok = await _exercise_seat(host, client, returning, port, path, clock)
	await _free_seat_scene(returning)
	await _free_seat_scene(client)
	await _free_seat_scene(host)
	DirAccess.remove_absolute(path)
	clock.match_seconds = saved_match_seconds
	return 0 if ok else 1


func _exercise_seat(
	host: Node, client: Node, returning: Node, port: int, path: String, clock: Node
) -> bool:
	var legacy := await _disconnect_and_checkpoint(host, client, port, path, clock)
	if legacy == null:
		return false
	var legacy_record: Dictionary = legacy.client_progress[PROFILE]
	var seat: int = legacy_record["owner"]
	var identity: String = legacy_record["identity"]
	legacy_record.erase("seat_hold_remaining")
	legacy_record["seat_until"] = Time.get_unix_time_from_system() + 3600.0
	legacy.match_seconds = 100.0
	host.prepare_world(legacy.params, false, legacy)
	# The old deadline is capped at ten match seconds on load.
	clock.match_seconds = 109.0
	await physics_frame
	await physics_frame
	var saved := _save_seat(host, path)
	if saved == null:
		return false
	var record: Dictionary = saved.client_progress.get(PROFILE, {})
	var remaining := float(record.get("seat_hold_remaining", -1.0))
	if (
		record.get("owner") != seat
		or record.get("identity") != identity
		or remaining <= 0.0
		or remaining > 1.0
	):
		printerr(
			"FAIL seat reservation: migrated hold did not have the same owner and less than one second left"
		)
		return false

	# Freeze match progress until the rejoin handshake completes.
	clock.set_physics_process(false)
	var reclaimed := await _join_seat(host, returning, port)
	if reclaimed:
		var sessions := host.get_node("PlayerSessions")
		reclaimed = sessions.kingdom_owner.call(returning.multiplayer.get_unique_id()) == seat
		if not await _disconnect_seat(host, returning):
			reclaimed = false
	clock.set_physics_process(true)
	if not reclaimed:
		printerr("FAIL seat reservation: the original player could not reclaim the reserved home")
		return false

	return await _check_restored_checkpoint(host, path, clock, saved)


func _disconnect_and_checkpoint(
	host: Node, client: Node, port: int, path: String, clock: Node
) -> WorldSave:
	if not await _join_seat(host, client, port):
		return null
	var sessions := host.get_node("PlayerSessions")
	var peer_id := client.multiplayer.get_unique_id()
	var seat: int = sessions.kingdom_owner.call(peer_id)
	var anchor: Vector2i = sessions.island_homes[0]
	if not await _disconnect_seat(host, client):
		return null
	var legacy := _save_seat(host, path)
	if legacy == null:
		return null
	var legacy_record: Dictionary = legacy.client_progress.get(PROFILE, {})
	if legacy_record.get("owner") != seat:
		printerr("FAIL seat reservation: disconnect did not checkpoint the home")
		return null
	var map := host.get_node("World/worldMap") as TileMap
	clock.match_seconds += 10.0
	await physics_frame
	await physics_frame
	if map.structure_placement_at(anchor).get("owner") != 0:
		printerr("FAIL seat reservation: ten match seconds did not release the home")
		return null
	return legacy


func _check_restored_checkpoint(host: Node, path: String, clock: Node, saved: WorldSave) -> bool:
	var record: Dictionary = saved.client_progress[PROFILE]
	var seat: int = record["owner"]
	var anchor := saved.island_homes[0]
	var remaining: float = record["seat_hold_remaining"]
	var map := host.get_node("World/worldMap") as TileMap
	# Restore the checkpoint at an unrelated match age. The remaining hold is portable.
	saved.match_seconds = 500.0
	host.prepare_world(saved.params, false, saved)
	if map.structure_placement_at(anchor).get("owner") != seat:
		printerr("FAIL seat reservation: restart lost the reserved castle owner")
		return false
	clock.match_seconds = 500.0 + remaining - 0.01
	await physics_frame
	await physics_frame
	var expired := _save_seat(host, path)
	if expired == null:
		return false
	var archived: Dictionary = expired.client_progress.get(PROFILE, {})
	var home: Dictionary = map.structure_placement_at(anchor)
	if (
		home.get("owner") != 0
		or home.get("home_owner") != seat
		or archived.get("identity") != record["identity"]
		or archived.get("home_seat") != seat
		or int(archived.get("owner", 0)) <= seat
	):
		printerr(
			"FAIL seat reservation: deadline did not release the castle and archive its player"
		)
		return false
	return true


func _mount_seat_scene() -> Node:
	var scene := mount_main_scene()
	set_multiplayer(SceneMultiplayer.new(), scene.get_path())
	return scene


func _free_seat_scene(scene: Node) -> void:
	var path := scene.get_path()
	var peer := scene.multiplayer.multiplayer_peer
	scene.queue_free()
	await process_frame
	if peer != null:
		peer.close()
	set_multiplayer(null, path)


func _join_seat(host: Node, client: Node, port: int) -> bool:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client("127.0.0.1", port) != OK:
		return false
	var sessions := client.get_node("PlayerSessions")
	sessions.key_path_override = "user://test-seat-reservations-%d.key" % port
	sessions.configure_client("127.0.0.1", port, "Seat Player")
	client.multiplayer.multiplayer_peer = peer
	return await wait_until(
		func() -> bool:
			return (
				peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
				and host.has_node("World/%d" % peer.get_unique_id())
				and client.has_node("World/%d" % peer.get_unique_id())
			),
		10000
	)


func _disconnect_seat(host: Node, client: Node) -> bool:
	var peer_id := client.multiplayer.get_unique_id()
	client.multiplayer.multiplayer_peer.close()
	client.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	var removed := await wait_until(
		func() -> bool: return not host.has_node("World/%d" % peer_id), 5000
	)
	if not removed:
		printerr("FAIL seat reservation: disconnected player remained on the server")
	return removed


func _save_seat(host: Node, path: String) -> WorldSave:
	var saved: Dictionary = host.save_world("seat-reservations", path)
	if not saved["error"].is_empty():
		printerr("FAIL seat reservation: ", saved["error"])
		return null
	return MapSave.load_world(path)["world"]
