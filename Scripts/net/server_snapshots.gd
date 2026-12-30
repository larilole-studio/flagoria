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
