extends RefCounted

enum Packet { BEGIN = 1, PART, FINISH, ACK, SPAWN_READY, STRUCTURES }

const BuildVersion = preload("res://Scripts/shell/build_version.gd")
const PeerSend := preload("res://Scripts/net/peer_send.gd")
const FRAME_AND_COMMAND_BYTES := 5
const MAP_PACKET_TYPE_BYTES := 1
const OVERHEAD_BYTES := FRAME_AND_COMMAND_BYTES + MAP_PACKET_TYPE_BYTES
const CHUNK_BYTES := 32 * 1024 - OVERHEAD_BYTES
const LIVE_RESERVE_BYTES := 16 * 1024
const UDP_CUT_ROWS := 500
const SPAWN_RADIUS := 24
const STRUCTURES_PER_PACKET := 2
const CHART_CHUNKS_PER_MESSAGE := 128


class Transfer:
	var edits: Array
	var encoded: PackedByteArray
	var offset := 0
	var awaiting_ack := false
	var play_time: float
	var spawn_area: Rect2i
	var structure_ids: Array
	var structure_offset := 0

	func _init(rows: Array, now: float, area: Rect2i, ids: Array) -> void:
		edits = rows
		encoded = var_to_bytes(rows)
		play_time = now
		spawn_area = area
		structure_ids = ids


var client_complete := false
var _pending: Dictionary[int, Transfer] = {}
var _charts: Dictionary[int, Array] = {}
var _incoming := PackedByteArray()
var _receiving := false
var _admission_ack := false
var _playable_frame := 0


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
		var cell: Vector2i = (
			world.local_to_map(spot) if spot.is_finite() else world.resolve_player_spawn()
		)
		var spawn_area := Rect2i(cell, Vector2i.ONE).grow(SPAWN_RADIUS)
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
		_enqueue(peer_id, _edits(game, spawn_area), world.play_time, spawn_area)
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
		world.resolve_player_spawn(),
		game.get_node("World/StructureRequests").wall_snapshot()
	)
	_sync_after_map(peer_id, game)
	for i in range(1, parts.size()):
		game.rpc_id(peer_id, "receive_join_cuts", parts[i])
	game.get_node("World/TowerGuns").sync_to_peer(peer_id)
	game.rpc_id(peer_id, "receive_join_complete")


func _edits(game: Node, spawn_area := Rect2i()) -> Array:
	var world = game.get_node("World/worldMap")
	var cuts: Dictionary = world.object_changes()
	var structures: Array = world.structures_for_sync(true)
	var bridges: Array = world.bridges_for_sync()
	var walls: Array = game.get_node("World/StructureRequests").wall_snapshot(true)
	if spawn_area.has_area():
		var nearby := {}
		for chunk in cuts:
			var chunk_index: Vector2i = WorldSave.parse_cell(chunk)
			var size := Vector2i.ONE * WorldSave.CHUNK_SIZE
			if not Rect2i(chunk_index * WorldSave.CHUNK_SIZE, size).intersects(spawn_area):
				continue
			for key in cuts[chunk]:
				if spawn_area.has_point(WorldSave.parse_cell(key)):
					if not nearby.has(chunk):
						nearby[chunk] = {}
					nearby[chunk][key] = cuts[chunk][key]
		cuts = nearby
		var anchors := spawn_area.grow(8)
		structures = structures.filter(func(row: Array) -> bool: return anchors.has_point(row[2]))
		bridges = bridges.filter(
			func(row: Array) -> bool: return spawn_area.has_point(Vector2i(row[0], row[1]))
		)
		walls[0] = walls[0].filter(func(row: Array) -> bool: return spawn_area.has_point(row[0]))
		walls[1] = walls[1].filter(func(row: Array) -> bool: return anchors.has_point(row[0]))
	var solved := {}
	for row: Array in walls[0]:
		solved[row[0]] = row.pop_back()
	walls.append(solved)
	return [cuts, structures, bridges, walls, spawn_area]


func receive(sender: int, message: PackedByteArray, game: Node) -> void:
	var edits := _receive(game.multiplayer, sender, message)
	if edits.is_empty():
		return
	var world = game.get_node("World/worldMap")
	if message[0] == Packet.STRUCTURES:
		world.replace_structures(edits, null, true)
		return
	world.replace_object_changes(edits[0])
	world.replace_bridges(edits[2])
	world.replace_structures(edits[1], null, true)
	game.get_node("World/StructureRequests").install_wall_snapshot(edits[3])
	if message[0] == Packet.SPAWN_READY:
		world.set_meta(&"join_spawn_area", edits[4].grow(-2))
		client_complete = true
		_admission_ack = true
	else:
		world.remove_meta(&"join_spawn_area")
		_receiving = false


func _sync_after_map(peer_id: int, game: Node) -> void:
	game.get_node("PlayerSessions").sync_to_peer(peer_id)
	_send_chart(peer_id, game.get_node("PlayerSessions"), false)
	game.get_node("PlayerSessions").publish_roster()
	_sync_world_details(peer_id, game)


func _sync_world_details(peer_id: int, game: Node) -> void:
	var requests := game.get_node_or_null("World/StructureRequests")
	if requests != null:
		requests.sync_to_peer(peer_id, false)
	var capture := game.get_node_or_null("World/TowerCapture")
	if capture != null:
		capture.sync_ruins_to_peer(peer_id)
	var cities := game.get_node_or_null("World/Cities")
	if cities != null:
		cities.sync_to_peer(peer_id)
	if capture != null:
		capture.sync_to_peer(peer_id)


func _enqueue(peer_id: int, edits: Array, now: float, area := Rect2i(), ids := []) -> void:
	_pending[peer_id] = Transfer.new(edits, now, area, ids)


func forget(peer_id: int) -> void:
	_pending.erase(peer_id)
	_charts.erase(peer_id)


func reset_client(game: Node, receiving := false) -> void:
	client_complete = false
	_incoming.clear()
	_receiving = receiving
	_admission_ack = false
	_playable_frame = 0
	var world := game.get_node_or_null("World/worldMap")
	if world != null:
		world.remove_meta(&"join_spawn_area")
		if not receiving:
			world.remove_meta(&"join_input_pending")


func service(game: Node) -> void:
	if _admission_ack:
		var world := game.get_node("World/worldMap")
		if world.get_meta(&"join_input_pending", false):
			return
		if _playable_frame == 0:
			_playable_frame = Engine.get_physics_frames() + 1
		elif Engine.get_physics_frames() >= _playable_frame:
			var client_api := game.multiplayer as SceneMultiplayer
			_admission_ack = client_api.send_bytes(PackedByteArray([Packet.ACK]), 1) != OK
		return
	if _pending.is_empty() and _charts.is_empty():
		return
	var api := game.multiplayer as SceneMultiplayer
	var server_peer := api.multiplayer_peer as PeerSend.WebSocketServerPeer
	var transport := PeerSend.websocket(api.multiplayer_peer)
	if transport == null:
		_pending.clear()
		_charts.clear()
		return
	_service_charts(game.get_node("PlayerSessions"), transport, api)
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
		if transfer.structure_offset < transfer.structure_ids.size():
			var ids := transfer.structure_ids.slice(
				transfer.structure_offset, transfer.structure_offset + STRUCTURES_PER_PACKET
			)
			var world = game.get_node("World/worldMap")
			var rows: Array = world.structures_for_sync(true, ids)
			var packet := PackedByteArray([Packet.STRUCTURES])
			packet.append_array(var_to_bytes(rows))
			var reserve := (
				socket.outbound_buffer_size - buffered - packet.size() - FRAME_AND_COMMAND_BYTES
			)
			if reserve >= LIVE_RESERVE_BYTES and api.send_bytes(packet, peer_id) == OK:
				if server_peer != null:
					server_peer.map_join_message_sent.emit(reserve)
				transfer.structure_offset += STRUCTURES_PER_PACKET
				transfer.awaiting_ack = true
			continue
		if transfer.edits.is_empty():
			_enqueue(peer_id, _edits(game), play_time)
			continue
		var headroom := socket.outbound_buffer_size - buffered - size - OVERHEAD_BYTES
		if headroom < LIVE_RESERVE_BYTES:
			continue
		if remaining == 0:
			var current := _edits(game, transfer.spawn_area)
			if not _same_edits(transfer.edits, current, play_time - transfer.play_time):
				_enqueue(peer_id, current, play_time, transfer.spawn_area)
				continue
			var kind := Packet.SPAWN_READY if transfer.spawn_area.has_area() else Packet.FINISH
			if api.send_bytes(PackedByteArray([kind]), peer_id) == OK:
				if server_peer != null:
					server_peer.map_join_message_sent.emit(headroom)
				forget(peer_id)
				if kind == Packet.SPAWN_READY:
					var sessions := game.get_node("PlayerSessions")
					sessions.sync_to_peer(peer_id)
					sessions.publish_roster()
					game.get_node("World/TowerCapture").sync_ruins_to_peer(peer_id)
					game.rpc_id(peer_id, "receive_join_complete")
					var near_ids: Array = current[1].map(func(row: Array) -> int: return row[4])
					var world := game.get_node("World/worldMap")
					var ids: Array = world.structures_for_sync(true).map(
						func(row: Array) -> int: return row[4]
					)
					ids = ids.filter(func(id: int) -> bool: return id not in near_ids)
					_enqueue(peer_id, [], play_time, Rect2i(), ids)
					_pending[peer_id].awaiting_ack = true
				else:
					_sync_world_details(peer_id, game)
					game.get_node("World/TowerGuns").sync_to_peer(peer_id)
					_send_chart(peer_id, game.get_node("PlayerSessions"), true)
			continue
		var kind := Packet.BEGIN if transfer.offset == 0 else Packet.PART
		var message := PackedByteArray([kind])
		message.append_array(transfer.encoded.slice(transfer.offset, transfer.offset + size))
		if api.send_bytes(message, peer_id) == OK:
			if server_peer != null:
				server_peer.map_join_message_sent.emit(headroom)
			transfer.offset += size
			transfer.awaiting_ack = true


func _send_chart(peer_id: int, sessions: Node, stream: bool) -> void:
	var charted: Variant = sessions.progress_for(peer_id).get("charted")
	if not charted is Dictionary or charted.is_empty():
		return
	var parts: Array[Dictionary] = []
	var part := {}
	for chunk in charted:
		part[chunk] = charted[chunk]
		if part.size() == CHART_CHUNKS_PER_MESSAGE:
			parts.append(part)
			part = {}
	parts.append(part)
	if stream:
		_charts[peer_id] = parts
	else:
		for i in parts.size():
			sessions.rpc_id(peer_id, &"_receive_chart", parts[i], i == parts.size() - 1)


func _service_charts(
	sessions: Node, transport: WebSocketMultiplayerPeer, api: SceneMultiplayer
) -> void:
	for peer_id: int in _charts.keys():
		if not PeerSend.is_open(api, peer_id):
			_charts.erase(peer_id)
			continue
		var socket := transport.get_peer(peer_id)
		var parts: Array = _charts[peer_id]
		var complete := parts.size() == 1
		var size := var_to_bytes(parts[0]).size() + 256
		if (
			socket.get_current_outbound_buffered_amount() + size + LIVE_RESERVE_BYTES
			> socket.outbound_buffer_size
		):
			continue
		if sessions.rpc_id(peer_id, &"_receive_chart", parts[0], complete) == OK:
			parts.pop_front()
			if complete:
				_charts.erase(peer_id)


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
	if kind in [Packet.FINISH, Packet.SPAWN_READY] and message.size() == 1:
		var rows: Variant = bytes_to_var(_incoming)
		_incoming.clear()
		return rows if rows is Array and rows.size() == 5 else []
	if (
		kind == Packet.STRUCTURES
		and client_complete
		and message.size() > 1
		and message.size() <= CHUNK_BYTES + 1
	):
		var rows: Variant = bytes_to_var(message.slice(1))
		api.send_bytes(PackedByteArray([Packet.ACK]), 1)
		return rows if rows is Array else []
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
