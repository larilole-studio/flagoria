extends RefCounted
## Re-dials Join until the budget runs out.
## One ENet dial sends its last connect packet about 1.5 s in, then waits
## out the rest of the 3 s cap. A host that starts polling in that gap is
## still alive (a 1.2 s stall before listen connects; 1.6 s does not).
## Re-dial every 1 s for 6 s, which still connects through a 4 s stall, and
## an unanswered join still returns inside the 8 s menu check.

const SavedServers = preload("res://Scripts/shell/saved_servers.gd")
const JoinAddress = preload("res://Scripts/net/join_address.gd")
const JoinEnetTimeout = preload("res://Scripts/net/join_enet_timeout.gd")

const BUDGET_MS := 6000
const REDIAL_MS := 1000
const RESUME_DISCONNECT_GRACE_MS := 60000

var until := 0
var redial_at := 0
var closing := false
var waiting_for_snapshot := false
var snapshot_received := false
var _using_websocket := false
var _websocket_url := ""
var _try_udp := false
var _username := ""
var _invite_code := ""
var _appearance: Dictionary
var _password_required := false
var _admitted_peer_id := 0
var _app_paused := false
var _disconnected_while_paused := false
var _resume_grace_until := 0


func prepare(main: Node, parsed: Dictionary, appearance: Variant) -> void:
	_websocket_url = parsed.get("websocket_url", "")
	_try_udp = parsed.get("try_udp", false)
	if _try_udp and main._join_port != JoinAddress.DEFAULT_PORT:
		_websocket_url = ""
		_try_udp = false
	var menu := main.get_node("CanvasLayer2/MainMenu")
	var profile = menu.player_profile
	profile.set_username(menu.join_name_entry.text)
	_username = profile.username
	var invite := main.get_node_or_null("%JoinInviteCode") as LineEdit
	_invite_code = invite.text if invite != null else ""
	_appearance = appearance if appearance is Dictionary else menu.join_appearance()


func resolved_address(main: Node) -> String:
	if _using_websocket and _try_udp:
		return _websocket_url.trim_suffix(":443")
	var endpoint: String = main._join_address
	if not _using_websocket and ":" not in endpoint:
		if main._join_port != JoinAddress.DEFAULT_PORT or JoinAddress.is_domain(main._join_host):
			return "%s:%d" % [main._join_host, main._join_port]
	return endpoint


func _rejoin_details(main: Node, allow_udp: bool) -> Dictionary:
	if _admitted_peer_id == 0 or (not _using_websocket and not allow_udp):
		return {}
	return {
		"address": resolved_address(main),
		"username": _username,
		"appearance": main.get_node("PlayerSessions").appearance_for(_admitted_peer_id),
		"password_required": _password_required,
	}


func transport_label() -> String:
	if _try_udp:
		return "WebSocket or UDP"
	return "UDP" if _websocket_url.is_empty() else "WebSocket"


func begin(main: Node) -> void:
	_resume_grace_until = 0
	_start_transport(main, not _websocket_url.is_empty())


func _start_transport(main: Node, websocket: bool) -> void:
	_using_websocket = websocket
	var menu := main.get_node("CanvasLayer2/MainMenu")
	var identity_endpoint: String = _websocket_url if websocket else main._join_host
	var identity_port: int = 443 if websocket and _try_udp else main._join_port
	_admitted_peer_id = 0
	main.get_node("PlayerSessions").configure_client(
		identity_endpoint,
		identity_port,
		_username,
		_appearance,
		func() -> String:
			_password_required = true
			return menu.password_entry.text,
		_invite_code
	)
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
	_password_required = false
	var peer: MultiplayerPeer
	var err: Error
	if not _using_websocket:
		var enet := ENetMultiplayerPeer.new()
		peer = enet
		err = enet.create_client(main._join_host, main._join_port)
	else:
		var websocket := WebSocketMultiplayerPeer.new()
		peer = websocket
		err = websocket.create_client(_websocket_url)
	main.session_peer = peer
	if err != OK:
		_fail_transport(main, false)
		return
	var mp := main.multiplayer as MultiplayerAPI
	mp.multiplayer_peer = peer
	_ensure_signals(main, mp)
	JoinEnetTimeout.ensure_relax_on_connected(mp, peer as ENetMultiplayerPeer)
	if peer is ENetMultiplayerPeer:
		JoinEnetTimeout.apply_dial_timeout(peer)
	var world = main.get_node("World/worldMap")
	world.player_spawned = true


func _ensure_signals(main: Node, mp: MultiplayerAPI) -> void:
	if not mp.connected_to_server.is_connected(on_connected):
		mp.connected_to_server.connect(on_connected)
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


func on_application_notification(what: int, main: Node) -> void:
	if what == Node.NOTIFICATION_APPLICATION_PAUSED:
		_app_paused = _admitted_peer_id != 0
	elif what == Node.NOTIFICATION_APPLICATION_RESUMED and _app_paused:
		_app_paused = false
		_resume_grace_until = Time.get_ticks_msec() + RESUME_DISCONNECT_GRACE_MS
		if _disconnected_while_paused:
			_disconnected_while_paused = false
			on_disconnected.call_deferred(main)


func on_disconnected(main: Node) -> void:
	if waiting_for_snapshot:
		on_rejected("The server disconnected before the world finished loading.", main)
	elif not defers_failure():
		if _app_paused:
			_disconnected_while_paused = true
			return
		var automatic := Time.get_ticks_msec() < _resume_grace_until
		var details := _rejoin_details(main, automatic)
		if automatic and not details.is_empty():
			details["automatic"] = true
		main.leave_to_main_menu(details)


func on_connected() -> void:
	if closing or until == 0:
		return
	waiting_for_snapshot = true
	until = Time.get_ticks_msec() + BUDGET_MS


func service(main: Node) -> void:
	if until == 0:
		return
	var mp := main.multiplayer as MultiplayerAPI
	var peer := mp.multiplayer_peer
	var now := Time.get_ticks_msec()
	if waiting_for_snapshot:
		if (
			snapshot_received
			and main.world_params != null
			and main.has_node("World/%d" % mp.get_unique_id())
		):
			_finish_join(main)
		elif now >= until:
			on_rejected("The server took too long to send the world. Try joining again.", main)
		return
	if now >= until:
		_fail_transport(main, true)
		return
	if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		return  # The ENet peer is connected and the identity handshake is still running.
	if (
		peer is WebSocketMultiplayerPeer
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING
	):
		return
	if now >= redial_at:
		if _using_websocket and _try_udp:
			_start_transport(main, false)
		else:
			redial_at = now + REDIAL_MS
			open(main)


func _fail_transport(main: Node, timed_out: bool) -> void:
	if _using_websocket and _try_udp:
		_start_transport(main, false)
	else:
		main._on_join_failed(timed_out)


func defers_failure() -> bool:
	## The budget owns the retry. A cap that fires on a peer we already
	## replaced must not end the join early.
	return closing or until != 0


func abandon() -> void:
	until = 0
	waiting_for_snapshot = false
	snapshot_received = false


func set_closing(value: bool) -> void:
	closing = value


func on_rejected(message: String, main: Node) -> void:
	if not defers_failure():
		return
	main._cancel_join()
	var menu := main.get_node("CanvasLayer2/MainMenu")
	menu.password_entry.clear()
	menu.show_address_error(message)


func _finish_join(main: Node) -> void:
	abandon()
	_invite_code = ""
	_admitted_peer_id = main.multiplayer.get_unique_id()
	var chart := main.get_node("CanvasLayer1/MapChart") as MapChart
	chart.prepare_rejoin_spawn(main.get_node("World/%d" % _admitted_peer_id))
	SavedServers.remember(resolved_address(main))
	var menu := main.get_node("CanvasLayer2/MainMenu")
	menu.password_entry.clear()
	menu.enter_match()
