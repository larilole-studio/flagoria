extends RefCounted

const WebSocketServerPeer := preload("res://Scripts/net/websocket_server_peer.gd")


static func websocket(peer: MultiplayerPeer) -> WebSocketMultiplayerPeer:
	if peer is WebSocketServerPeer:
		return peer.transport
	return peer as WebSocketMultiplayerPeer


static func is_open(api: MultiplayerAPI, peer_id: int) -> bool:
	if peer_id not in api.get_peers():
		return false
	var transport := websocket(api.multiplayer_peer)
	if transport != null:
		var socket: WebSocketPeer = transport.get_peer(peer_id)
		return socket != null and socket.get_ready_state() == WebSocketPeer.STATE_OPEN
	return true
