class_name ServerSnapshots
extends RefCounted

const JOIN_INTERVAL_MS := 250
const MAX_PENDING_JOINS := 8

var clock: Callable = func() -> int: return Time.get_ticks_msec()
var _pending: Array[int] = []
var _next_snapshot_at := 0


func enqueue(peer_id: int, api: MultiplayerAPI) -> void:
	if _pending.size() < MAX_PENDING_JOINS:
		_pending.append(peer_id)
	else:
		api.multiplayer_peer.disconnect_peer(peer_id)


func forget(peer_id: int) -> void:
	_pending.erase(peer_id)


func service(api: MultiplayerAPI, send_snapshot: Callable) -> void:
	if _pending.is_empty() or clock.call() < _next_snapshot_at:
		return
	var peer_id: int = _pending.pop_front()
	if api.is_server() and api.get_peers().has(peer_id):
		send_snapshot.call(peer_id)
		_next_snapshot_at = int(clock.call()) + JOIN_INTERVAL_MS


static func player_spots(world: Node) -> Dictionary:
	var spots := {}
	for child in world.get_children():
		if child is CharacterBody2D:
			spots[str(child.name)] = child.position
	return spots


static func send_to_peer(game: Node, peer_id: int, cuts_per_message: int) -> void:
	var world_params: MapGenParams = game.world_params
	if world_params == null:
		return
	var player = game.get_node_or_null("World/" + str(peer_id))
	var sessions = game.get_node("PlayerSessions")
	if player == null and not sessions.island_homes.is_empty():
		return
	var spot: Vector2 = player.position if player else Vector2.INF
	var world = game.get_node("World/worldMap")
	var parts := WorldSave.split_changes(world.object_changes(), cuts_per_message)
	game.rpc_id(
		peer_id,
		"receive_map_params",
		world_params.to_dict(),
		spot,
		parts[0],
		world.structures_for_sync(true),
		world.bridges_for_sync(),
		player_spots(game.get_node("World")),
		world.resolve_player_spawn()
	)
	sessions.sync_to_peer(peer_id)
	sessions.publish_roster()
	var requests := game.get_node_or_null("World/StructureRequests")
	if requests != null:
		requests.sync_to_peer(peer_id)
	var capture := game.get_node_or_null("World/TowerCapture")
	if capture != null:
		capture.sync_ruins_to_peer(peer_id)
	var cities := game.get_node_or_null("World/Cities")
	if cities != null:
		cities.sync_to_peer(peer_id)
	if capture != null:
		capture.sync_to_peer(peer_id)
	for i in range(1, parts.size()):
		game.rpc_id(peer_id, "receive_join_cuts", parts[i])
	game.get_node("World/TowerGuns").sync_to_peer(peer_id)
