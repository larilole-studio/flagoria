extends RefCounted

enum Packet { BEGIN = 1, PART, FINISH, ACK }

const BuildVersion = preload("res://Scripts/shell/build_version.gd")
const PeerSend := preload("res://Scripts/net/peer_send.gd")
const FRAME_AND_COMMAND_BYTES := 5
const MAP_PACKET_TYPE_BYTES := 1
const OVERHEAD_BYTES := FRAME_AND_COMMAND_BYTES + MAP_PACKET_TYPE_BYTES
const CHUNK_BYTES := 32 * 1024 - OVERHEAD_BYTES
const LIVE_RESERVE_BYTES := 16 * 1024
const UDP_CUT_ROWS := 500


class Transfer:
	var edits: Array
	var encoded: PackedByteArray
	var offset := 0
	var awaiting_ack := false
	var play_time: float

	func _init(rows: Array, now: float) -> void:
		edits = rows
		encoded = var_to_bytes(rows)
		play_time = now


var client_complete := false
var _pending: Dictionary[int, Transfer] = {}
var _incoming := PackedByteArray()
var _receiving := false


func sync_to_peer(peer_id: int, game: Node, player_spots: Callable) -> void:
	if game.world_params == null:
		return
	var sessions := game.get_node("PlayerSessions")
	var player = game.get_node_or_null("World/" + str(peer_id))
	if player == null and not sessions.island_homes.is_empty():
		return
	var spot: Vector2 = player.position if player else Vector2.INF
	var world = game.get_node("World/worldMap")
	var map_data: Dictionary = game.world_params.to_dict()
	if not sessions.has_local_host:
		map_data["server_build"] = BuildVersion.display(true)
	if PeerSend.websocket(game.session_peer) != null:
		game.rpc_id(
			peer_id,
			"receive_map_params",
			map_data,
			spot,
			{},
			[],
			[],
			player_spots.call(),
			world.resolve_player_spawn()
		)
		_enqueue(peer_id, _edits(game), world.play_time)
		return
	var parts := WorldSave.split_changes(world.object_changes(), UDP_CUT_ROWS)
	game.rpc_id(
		peer_id,
		"receive_map_params",
		map_data,
		spot,
		parts[0],
		world.structures_for_sync(true),
		world.bridges_for_sync(),
		player_spots.call(),
		world.resolve_player_spawn()
	)
	_sync_after_map(peer_id, game, true)
	for i in range(1, parts.size()):
		game.rpc_id(peer_id, "receive_join_cuts", parts[i])
	game.get_node("World/TowerGuns").sync_to_peer(peer_id)
	game.rpc_id(peer_id, "receive_join_complete")


func _edits(game: Node) -> Array:
	var world = game.get_node("World/worldMap")
	return [
		world.object_changes(),
		world.structures_for_sync(true),
		world.bridges_for_sync(),
		game.get_node("World/StructureRequests").wall_snapshot(),
	]


func receive(sender: int, message: PackedByteArray, game: Node) -> void:
	var edits := _receive(game.multiplayer, sender, message)
	if edits.is_empty():
		return
	var world = game.get_node("World/worldMap")
	world.replace_object_changes(edits[0])
	world.replace_structures(edits[1])
	world.replace_bridges(edits[2])
	game.get_node("World/StructureRequests").install_wall_snapshot(edits[3])
	client_complete = true


func _sync_after_map(peer_id: int, game: Node, send_walls: bool) -> void:
	game.get_node("PlayerSessions").sync_to_peer(peer_id)
	game.get_node("PlayerSessions").publish_roster()
	var requests := game.get_node_or_null("World/StructureRequests")
	if requests != null:
		requests.sync_to_peer(peer_id, send_walls)
	var capture := game.get_node_or_null("World/TowerCapture")
	if capture != null:
		capture.sync_ruins_to_peer(peer_id)
	var cities := game.get_node_or_null("World/Cities")
	if cities != null:
		cities.sync_to_peer(peer_id)
	if capture != null:
		capture.sync_to_peer(peer_id)


func _enqueue(peer_id: int, edits: Array, now: float) -> void:
	_pending[peer_id] = Transfer.new(edits, now)


func forget(peer_id: int) -> void:
	_pending.erase(peer_id)


func reset_client(receiving := false) -> void:
	client_complete = false
	_incoming.clear()
	_receiving = receiving


func service(game: Node) -> void:
	if _pending.is_empty():
		return
	var api := game.multiplayer as SceneMultiplayer
	var server_peer := api.multiplayer_peer as PeerSend.WebSocketServerPeer
	var transport := PeerSend.websocket(api.multiplayer_peer)
	if transport == null:
		_pending.clear()
		return
	var play_time: float = game.get_node("World/worldMap").play_time
	for peer_id: int in _pending.keys():
		var transfer := _pending[peer_id]
		if transfer.awaiting_ack:
			continue
		var socket := transport.get_peer(peer_id)
		if socket == null or socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
			forget(peer_id)
			continue
		var remaining := transfer.encoded.size() - transfer.offset
		var size := mini(remaining, CHUNK_BYTES)
		var buffered := socket.get_current_outbound_buffered_amount()
		var headroom := socket.outbound_buffer_size - buffered - size - OVERHEAD_BYTES
		if headroom < LIVE_RESERVE_BYTES:
			continue
		if remaining == 0:
			var current := _edits(game)
			if not _same_edits(transfer.edits, current, play_time - transfer.play_time):
				_enqueue(peer_id, current, play_time)
			elif api.send_bytes(PackedByteArray([Packet.FINISH]), peer_id) == OK:
				if server_peer != null:
					server_peer.map_join_message_sent.emit(headroom)
				forget(peer_id)
				_sync_after_map(peer_id, game, false)
				game.get_node("World/TowerGuns").sync_to_peer(peer_id)
				game.rpc_id(peer_id, "receive_join_complete")
			continue
		var kind := Packet.BEGIN if transfer.offset == 0 else Packet.PART
		var message := PackedByteArray([kind])
		message.append_array(transfer.encoded.slice(transfer.offset, transfer.offset + size))
		if api.send_bytes(message, peer_id) == OK:
			if server_peer != null:
				server_peer.map_join_message_sent.emit(headroom)
			transfer.offset += size
			transfer.awaiting_ack = true


func _receive(api: SceneMultiplayer, sender: int, message: PackedByteArray) -> Array:
	if message.is_empty() or PeerSend.websocket(api.multiplayer_peer) == null:
		return []
	var kind := message[0]
	if api.is_server():
		if kind == Packet.ACK and message.size() == 1 and _pending.has(sender):
			_pending[sender].awaiting_ack = false
		return []
	if sender != 1 or not _receiving:
		return []
	if kind == Packet.FINISH and message.size() == 1:
		var rows: Variant = bytes_to_var(_incoming)
		reset_client()
		return rows if rows is Array and rows.size() == 4 else []
	if kind == Packet.BEGIN:
		_incoming.clear()
	if (
		kind in [Packet.BEGIN, Packet.PART]
		and message.size() > 1
		and message.size() <= CHUNK_BYTES + 1
	):
		_incoming.append_array(message.slice(1))
		api.send_bytes(PackedByteArray([Packet.ACK]), 1)
	return []


static func _same_edits(previous: Array, current: Array, elapsed: float) -> bool:
	for i in range(1, previous.size()):
		if previous[i] != current[i]:
			return false
	var before: Dictionary = previous[0]
	var after: Dictionary = current[0]
	if before.size() != after.size():
		return false
	for chunk in before:
		var cells: Dictionary = before[chunk]
		var latest: Dictionary = after.get(chunk, {})
		if cells.size() != latest.size():
			return false
		for cell in cells:
			var old: Dictionary = cells[cell]
			var row: Dictionary = latest.get(cell, {}).duplicate()
			if old.has("age") and absf(float(old["age"]) + elapsed - row.get("age", INF)) < 0.001:
				row["age"] = old["age"]
			if old != row:
				return false
	return true
