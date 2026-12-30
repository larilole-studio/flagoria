extends RefCounted


static func is_open(api: MultiplayerAPI, peer_id: int) -> bool:
	if peer_id not in api.get_peers():
		return false
	var transport := api.multiplayer_peer
	if transport is WebSocketMultiplayerPeer:
		var socket: WebSocketPeer = transport.get_peer(peer_id)
		return socket != null and socket.get_ready_state() == WebSocketPeer.STATE_OPEN
	return true
