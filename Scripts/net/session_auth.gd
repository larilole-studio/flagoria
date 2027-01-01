extends RefCounted

const DeviceJoin = preload("res://Scripts/net/device_join.gd")
const DeviceKey = preload("res://Scripts/net/device_key.gd")
const JoinAppearance = preload("res://Scripts/net/join_appearance.gd")
const JoinHandshake = preload("res://Scripts/net/join_handshake.gd")
const JoinAuthentication = preload("res://Scripts/net/join_authentication.gd")
const DedicatedServer = preload("res://Scripts/net/dedicated_server.gd")
const PeerSend := preload("res://Scripts/net/peer_send.gd")
const MAX_NAME_LENGTH := 24
const AUTH_BURST := 6.0
const AUTH_PER_SECOND := 3.0
const ADDRESS_AUTH_BURST := 3
const ADDRESS_AUTH_REFILL_MS := 1000
const AUTH_TIMEOUT_SECONDS := 8.0
const WEBSOCKET_HEARTBEAT_SECONDS := 25.0

var handshake := JoinHandshake.new()
var device_join := DeviceJoin.new()
var username_bindings: Dictionary[String, String] = {}
var _api: SceneMultiplayer
var _crypto := Crypto.new()
var _join_auth := JoinAuthentication.new(_crypto)
var _challenges: Dictionary[int, PackedByteArray] = {}
var _limited := false
var _open_admission := false
var _address_next_at: Dictionary[String, int] = {}
var _auth_tokens := AUTH_BURST
var _auth_refilled_at := 0
var _admit_peer: Callable
var _forget_peer: Callable


func prepare_local_key() -> void:
	if DisplayServer.get_name() != "headless" and "--server" not in OS.get_cmdline_user_args():
		DeviceKey.prepare.call_deferred()


func configure_host(
	api: SceneMultiplayer,
	admit_peer: Callable,
	forget_peer: Callable,
	password: String,
	reserve_seconds: int,
	require_invite: bool
) -> void:
	_attach(api)
	_join_auth.configure_host(password)
	_admit_peer = admit_peer
	_forget_peer = forget_peer
	_limited = reserve_seconds >= 0
	_open_admission = _limited and not require_invite
	_address_next_at.clear()
	handshake.configure(_limited)
	_api.auth_callback = _accept_proof
	_api.peer_authenticating.connect(_offer_version)
	_api.peer_authentication_failed.connect(_authentication_failed)
	if _limited:
		_api.peer_disconnected.connect(_disconnected)
		_api.auth_timeout = AUTH_TIMEOUT_SECONDS
		_auth_refilled_at = Time.get_ticks_msec()


func configure_client(
	api: SceneMultiplayer,
	host: String,
	port: int,
	username: String,
	appearance: Dictionary,
	key_path_override: String,
	read_password: Callable,
	invite_code: String
) -> void:
	_attach(api)
	handshake.configure(false)
	var key := DeviceKey.load_or_create(
		host if "://" in host else host.to_lower(), port, key_path_override
	)
	device_join.configure_client(key, invite_code)
	_join_auth.configure_client(key, clean_name(username), appearance, read_password)
	_api.auth_callback = _respond_to_challenge


func _attach(api: SceneMultiplayer) -> void:
	if _api == api:
		return
	detach()
	_api = api
	_api.peer_connected.connect(_enable_websocket_heartbeat)


func detach() -> void:
	if _api == null:
		return
	_api.peer_connected.disconnect(_enable_websocket_heartbeat)
	if _api.auth_callback in [_accept_proof, _respond_to_challenge]:
		_api.auth_callback = Callable()
	if _api.peer_authenticating.is_connected(_offer_version):
		_api.peer_authenticating.disconnect(_offer_version)
		_api.peer_authentication_failed.disconnect(_authentication_failed)
	if _api.peer_disconnected.is_connected(_disconnected):
		_api.peer_disconnected.disconnect(_disconnected)
	handshake.server_stopping()
	_api = null


func _enable_websocket_heartbeat(peer_id: int) -> void:
	var websocket := PeerSend.websocket(_api.multiplayer_peer)
	if websocket != null and (_api.is_server() or peer_id == 1):
		websocket.get_peer(peer_id).heartbeat_interval = WEBSOCKET_HEARTBEAT_SECONDS


func service() -> void:
	if _api.refuse_new_connections and _auth_open():
		_api.refuse_new_connections = false


func _auth_open(newly_pending := 0) -> bool:
	var now := Time.get_ticks_msec()
	var elapsed := (now - _auth_refilled_at) / 1000.0
	_auth_refilled_at = now
	_auth_tokens = minf(AUTH_BURST, _auth_tokens + elapsed * AUTH_PER_SECOND)
	var pending := _api.get_authenticating_peers().size() - newly_pending
	return (
		_auth_tokens >= 1.0
		and pending < DedicatedServer.MAX_AUTHENTICATING
		and _api.get_peers().size() + pending < DedicatedServer.MAX_REMOTE_CONNECTIONS
	)


func _disconnected(peer_id: int) -> void:
	handshake.disconnected(peer_id, "peer_connection_closed")


func disconnect_for_rejoin(peer_id: int) -> void:
	_disconnected(peer_id)
	_api.disconnect_peer(peer_id)


func _authentication_failed(peer_id: int) -> void:
	_challenges.erase(peer_id)
	handshake.authentication_failed(peer_id)
	_forget_peer.call(peer_id)


func _allow_address(peer_id: int) -> bool:
	var transport := _api.multiplayer_peer
	var websocket := PeerSend.websocket(transport)
	var address: String
	if websocket != null:
		address = websocket.get_peer_address(peer_id)
	else:
		address = (transport as ENetMultiplayerPeer).get_peer(peer_id).get_remote_address()
	var now := Time.get_ticks_msec()
	for expired: String in _address_next_at.keys():
		if _address_next_at[expired] <= now:
			_address_next_at.erase(expired)
	var next_at := maxi(now, _address_next_at.get(address, now))
	if next_at - now > (ADDRESS_AUTH_BURST - 1) * ADDRESS_AUTH_REFILL_MS:
		return false
	_address_next_at[address] = next_at + ADDRESS_AUTH_REFILL_MS
	return true


func _offer_version(peer_id: int) -> void:
	handshake.connected(peer_id)
	if _limited:
		if not _auth_open(1):
			handshake.reject(_api, peer_id, "admission limit reached")
			_disconnect_rejected.call_deferred(peer_id)
			return
		if _open_admission and not _allow_address(peer_id):
			handshake.reject(_api, peer_id, "address admission limit reached")
			_disconnect_rejected.call_deferred(peer_id)
			return
		_auth_tokens -= 1.0
		_api.refuse_new_connections = not _auth_open()
	handshake.offer(_api, peer_id)


func reject_spawn(peer_id: int, no_home: bool) -> void:
	var reason := "no starting island available" if no_home else "admission permission changed"
	handshake.log_peer(peer_id, "rejected: " + reason)
	handshake.disconnected(peer_id, "join_rejected")
	_api.multiplayer_peer.disconnect_peer(peer_id)


func _disconnect_rejected(peer_id: int) -> void:
	if _api != null and _api.get_authenticating_peers().has(peer_id):
		_api.disconnect_peer(peer_id)
		if handshake.rejected.has(peer_id):
			_authentication_failed(peer_id)


func _respond_to_challenge(peer_id: int, data: PackedByteArray) -> void:
	if peer_id == 1 and not handshake.handle_client_message(_api, peer_id, data):
		_join_auth.respond(_api, peer_id, data, device_join.make_invite_proof)


func _accept_proof(peer_id: int, proof: PackedByteArray) -> void:
	if handshake.rejected.has(peer_id):
		return
	var challenge: PackedByteArray = _challenges.get(peer_id, PackedByteArray())
	if challenge.is_empty():
		if handshake.check_version(_api, peer_id, proof):
			challenge = _join_auth.new_challenge()
			_challenges[peer_id] = challenge
			_api.send_auth(peer_id, challenge)
		return
	var identity_proof: Variant = _join_auth.check_password(_api, peer_id, challenge, proof)
	if identity_proof == null:
		handshake.reject(_api, peer_id, "wrong password")
		return
	var message := JoinAppearance.unwrap(identity_proof)
	if message.is_empty():
		handshake.reject(_api, peer_id, "invalid identity message")
		return
	proof = message["proof"]
	var username := ""
	var invite_proof := PackedByteArray()
	if (
		proof.size() > 1
		and proof[0] in [JoinAuthentication.NAMED_PROOF, JoinAuthentication.INVITE_PROOF]
	):
		var name_end := 2 + proof[1]
		var has_invite := proof[0] == JoinAuthentication.INVITE_PROOF
		var key_end := proof.size() - (DeviceJoin.INVITE_PROOF_BYTES if has_invite else 0)
		if proof[1] == 0 or name_end >= key_end or proof[1] > MAX_NAME_LENGTH * 4:
			handshake.reject(_api, peer_id, "invalid name field")
			return
		username = clean_name(proof.slice(2, name_end).get_string_from_utf8())
		if username.is_empty():
			handshake.reject(_api, peer_id, "empty name field")
			return
		if has_invite:
			invite_proof = proof.slice(key_end)
		proof = proof.slice(name_end, key_end)
	_admit_verified(
		peer_id, proof, challenge.slice(0, -1), username, message["choice"], invite_proof
	)


func _admit_verified(
	peer_id: int,
	proof: PackedByteArray,
	challenge: PackedByteArray,
	username: String,
	choice: Dictionary,
	invite_proof: PackedByteArray
) -> void:
	var identity := ""
	var key: CryptoKey
	if proof != PackedByteArray([0]):
		key = DeviceKey.verified_public_key(proof, challenge, username)
		if key == null:
			handshake.reject(_api, peer_id, "invalid identity proof")
			return
		identity = DeviceKey.fingerprint(key)
	elif _open_admission:
		handshake.reject(_api, peer_id, "device identity required", JoinHandshake.IDENTITY_REQUIRED)
		return
	var invite := {}
	if not invite_proof.is_empty():
		invite = {
			"proof": invite_proof,
			"context": DeviceJoin.invite_context(challenge, username, identity)
		}
	var rejection: int = _admit_peer.call(peer_id, username, identity, choice, invite)
	if rejection != 0:
		var reason := (
			"no starting island available"
			if rejection == JoinHandshake.NO_HOME
			else "unverified or active username"
		)
		handshake.reject(_api, peer_id, reason, rejection)
		_forget_peer.call(peer_id)
		return
	device_join.remember(peer_id, key)
	_challenges.erase(peer_id)
	if (
		_api.send_auth(peer_id, PackedByteArray([JoinAuthentication.AUTH_VERSION])) != OK
		or _api.complete_auth(peer_id) != OK
	):
		_forget_peer.call(peer_id)
		_api.disconnect_peer(peer_id)


static func clean_name(value: String) -> String:
	return value.strip_escapes().strip_edges().left(MAX_NAME_LENGTH)
