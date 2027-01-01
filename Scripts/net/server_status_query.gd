extends RefCounted

const WebSocketServerPeer := preload("res://Scripts/net/websocket_server_peer.gd")
const TIMEOUT_MS := 2000

var _socket := WebSocketPeer.new()
var _deadline: int


func _init(endpoint: String, now: int) -> void:
	_deadline = now + TIMEOUT_MS
	var url := endpoint
	if "?" not in url and "/" not in url.get_slice("://", 1):
		url += "/"
	url += ("&" if "?" in url else "?") + WebSocketServerPeer.STATUS_QUERY
	if _socket.connect_to_url(url) != OK:
		cancel()


func poll(now: int) -> Variant:
	_socket.poll()
	if _socket.get_ready_state() != WebSocketPeer.STATE_CLOSED and now < _deadline:
		return null
	cancel()
	if _socket.get_close_code() != WebSocketServerPeer.STATUS_CLOSE_CODE:
		return {}
	var status: Variant = JSON.parse_string(_socket.get_close_reason())
	if not status is Dictionary:
		return {}
	var online: Variant = status.get("online")
	var limit: Variant = status.get("limit")
	if not _is_count(online) or not _is_count(limit) or limit == 0:
		return {}
	return {"online": int(online), "limit": int(limit)}


func cancel() -> void:
	if _socket.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		_socket.close(-1)


static func _is_count(value: Variant) -> bool:
	return (
		(value is float or value is int)
		and is_finite(value)
		and value >= 0
		and value <= 2147483647
		and floor(value) == value
	)
