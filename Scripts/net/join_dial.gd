extends RefCounted
## Re-dials Join until the budget runs out.
## One ENet dial sends its last connect packet about 1.5 s in, then waits
## out the rest of the 3 s cap. A host that starts polling in that gap is
## still alive (a 1.2 s stall before listen connects; 1.6 s does not).
## Re-dial every 1 s for 6 s, which still connects through a 4 s stall, and
## an unanswered join still returns inside the 8 s menu check.

const JoinEnetTimeout = preload("res://Scripts/net/join_enet_timeout.gd")

const BUDGET_MS := 6000
const REDIAL_MS := 1000

var until := 0
var redial_at := 0
var closing := false


func configure_client(main: Node, appearance: Variant) -> void:
	var menu := main.get_node("CanvasLayer2/MainMenu")
	var choice: Dictionary = appearance if appearance is Dictionary else menu.join_appearance()
	var url: String = main._join_websocket_url
	var identity_endpoint: String = main._join_host if url.is_empty() else url
	var invite := main.get_node_or_null("%JoinInviteCode") as LineEdit
	main.get_node("PlayerSessions").configure_client(
		identity_endpoint,
		main._join_port,
		main.get_node("%JoinName").text,
		choice,
		invite.text if invite != null else ""
	)


func begin(main: Node) -> void:
	var now := Time.get_ticks_msec()
	until = now + BUDGET_MS
	redial_at = now + REDIAL_MS
	open(main)


func open(main: Node) -> void:
	## A fresh peer each attempt: close() then create_client on the same
	## object fails a second Join after a timeout.
	var previous := main.session_peer as MultiplayerPeer
	closing = true
	if previous != null:
		previous.close()
	closing = false
	var peer: MultiplayerPeer
	var err: Error
	var url: String = main._join_websocket_url
	if url.is_empty():
		var enet := ENetMultiplayerPeer.new()
		peer = enet
		err = enet.create_client(main._join_host, main._join_port)
	else:
		var websocket := WebSocketMultiplayerPeer.new()
		peer = websocket
		err = websocket.create_client(url)
	main.session_peer = peer
	if err != OK:
		until = 0
		main._on_join_failed()
		return
	var mp := main.multiplayer as MultiplayerAPI
	mp.multiplayer_peer = peer
	_ensure_signals(main, mp)
	if peer is ENetMultiplayerPeer:
		JoinEnetTimeout.ensure_relax_on_connected(mp, peer)
		JoinEnetTimeout.apply_dial_timeout(peer)
	var world = main.get_node("World/worldMap")
	world.player_spawned = true


func _ensure_signals(main: Node, mp: MultiplayerAPI) -> void:
	if not mp.connected_to_server.is_connected(main._on_join_connected):
		mp.connected_to_server.connect(main._on_join_connected)
	if not mp.connection_failed.is_connected(main._on_connection_failed):
		mp.connection_failed.connect(main._on_connection_failed)
	if not mp.server_disconnected.is_connected(main._on_server_disconnected):
		mp.server_disconnected.connect(main._on_server_disconnected)
	var scene_api := mp as SceneMultiplayer
	var on_auth_failed := _on_authentication_failed.bind(main)
	if not scene_api.peer_authentication_failed.is_connected(on_auth_failed):
		scene_api.peer_authentication_failed.connect(on_auth_failed)


func _on_authentication_failed(peer_id: int, main: Node) -> void:
	if peer_id == 1 and not closing and until != 0:
		main._on_join_failed.call_deferred()


func on_connected() -> bool:
	if closing or until == 0:
		return false
	until = 0
	return true


func service(main: Node) -> void:
	if until == 0:
		return
	var mp := main.multiplayer as MultiplayerAPI
	var peer := mp.multiplayer_peer
	var now := Time.get_ticks_msec()
	if now >= until:
		main._on_join_failed(true)
		return
	if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		return  # The ENet peer is connected and the identity handshake is still running.
	if (
		peer is WebSocketMultiplayerPeer
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING
	):
		return
	if now >= redial_at:
		redial_at = now + REDIAL_MS
		open(main)


func defers_failure() -> bool:
	## The budget owns the retry. A cap that fires on a peer we already
	## replaced must not end the join early.
	return closing or until != 0


func abandon() -> void:
	until = 0


func set_closing(value: bool) -> void:
	closing = value
