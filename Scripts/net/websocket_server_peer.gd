extends MultiplayerPeerExtension

signal packet_sent(peer: int, packet: PackedByteArray)
signal map_join_message_sent(headroom: int)

const STATUS_QUERY := "flagoria_status=1"
const STATUS_CLOSE_CODE := 4000
const STATUS_BURST := 12.0
const STATUS_PER_SECOND := 20.0

var transport: WebSocketMultiplayerPeer
var read_status: Callable
var _sockets: Dictionary[int, WebSocketPeer] = {}
var _target := 0
var _status_tokens := STATUS_BURST
var _status_refilled_at := 0


func _init(socket_transport: WebSocketMultiplayerPeer) -> void:
	transport = socket_transport
	transport.peer_connected.connect(_connected)
	transport.peer_disconnected.connect(_disconnected)


func _connected(peer: int) -> void:
	var socket := transport.get_peer(peer)
	if read_status.is_valid():
		var url_parts := socket.get_requested_url().split("?", true, 1)
		if (
			url_parts.size() == 2
			and (url_parts[1] == STATUS_QUERY or url_parts[1].ends_with("&" + STATUS_QUERY))
		):
			_close_with_status(socket)
			return
	_sockets[peer] = socket
	peer_connected.emit(peer)


func _close_with_status(socket: WebSocketPeer) -> void:
	var now := Time.get_ticks_msec()
	var elapsed := (now - _status_refilled_at) / 1000.0
	_status_refilled_at = now
	_status_tokens = minf(STATUS_BURST, _status_tokens + elapsed * STATUS_PER_SECOND)
	if _status_tokens < 1.0:
		socket.close(1013)
		return
	_status_tokens -= 1.0
	socket.close(STATUS_CLOSE_CODE, JSON.stringify(read_status.call()))


func _disconnected(peer: int) -> void:
	if _sockets.erase(peer):
		peer_disconnected.emit(peer)


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _target > 0:
		return _send(_target, buffer)
	for peer in _sockets:
		if peer != -_target:
			_send(peer, buffer)
	return OK


func _send(peer: int, buffer: PackedByteArray) -> Error:
	var socket: WebSocketPeer = _sockets.get(peer)
	if socket == null or socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return ERR_CONNECTION_ERROR
	var capacity := socket.outbound_buffer_size
	if capacity > 0 and socket.get_current_outbound_buffered_amount() + buffer.size() > capacity:
		socket.close(-1)
		return ERR_OUT_OF_MEMORY
	var error := socket.put_packet(buffer)
	if error == ERR_OUT_OF_MEMORY:
		socket.close(-1)
	if error == OK and packet_sent.has_connections():
		packet_sent.emit(peer, buffer)
	return error


func _poll() -> void:
	transport.poll()


func _close() -> void:
	transport.close()
	_sockets.clear()


func _disconnect_peer(peer: int, force: bool) -> void:
	transport.disconnect_peer(peer, force)
	if force:
		_sockets.erase(peer)


func _set_target_peer(peer: int) -> void:
	_target = peer


func _get_packet_script() -> PackedByteArray:
	return transport.get_packet()


func _get_available_packet_count() -> int:
	return transport.get_available_packet_count()


func _get_max_packet_size() -> int:
	return transport.get_max_packet_size()


func _get_packet_peer() -> int:
	return transport.get_packet_peer()


func _get_packet_channel() -> int:
	return transport.get_packet_channel()


func _get_packet_mode() -> TransferMode:
	return transport.get_packet_mode()


func _get_transfer_channel() -> int:
	return transport.transfer_channel


func _set_transfer_channel(channel: int) -> void:
	transport.transfer_channel = channel


func _get_transfer_mode() -> TransferMode:
	return transport.transfer_mode


func _set_transfer_mode(mode: TransferMode) -> void:
	transport.transfer_mode = mode


func _get_connection_status() -> ConnectionStatus:
	return transport.get_connection_status()


func _get_unique_id() -> int:
	return transport.get_unique_id()


func _is_server() -> bool:
	return true


func _is_server_relay_supported() -> bool:
	return transport.is_server_relay_supported()


func _is_refusing_new_connections() -> bool:
	return transport.refuse_new_connections


func _set_refuse_new_connections(enable: bool) -> void:
	transport.refuse_new_connections = enable
