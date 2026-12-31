extends RefCounted

const JoinAppearance = preload("res://Scripts/net/join_appearance.gd")
const JoinHandshake = preload("res://Scripts/net/join_handshake.gd")
const JoinAuthentication = preload("res://Scripts/net/join_authentication.gd")
const DedicatedServer = preload("res://Scripts/net/dedicated_server.gd")
const PeerSend := preload("res://Scripts/net/peer_send.gd")
const SIGNATURE_BYTES := 256
const MAX_PROOF_BYTES := 1024
const MAX_NAME_LENGTH := 24
const KEY_DIR := "user://multiplayer-identities"
const KEY_LOCK_SECONDS := 30
const AUTH_BURST := 6.0
const AUTH_PER_SECOND := 3.0
const AUTH_TIMEOUT_SECONDS := 8.0
const WEBSOCKET_HEARTBEAT_SECONDS := 25.0

var handshake := JoinHandshake.new()
var _api: SceneMultiplayer
var _crypto := Crypto.new()
var _join_auth := JoinAuthentication.new(_crypto)
var _challenges: Dictionary[int, PackedByteArray] = {}
var _limited := false
var _auth_tokens := AUTH_BURST
var _auth_refilled_at := 0
var _admit_peer: Callable
var _forget_peer: Callable


func configure_host(
	api: SceneMultiplayer,
	admit_peer: Callable,
	forget_peer: Callable,
	password: String,
	limited: bool
) -> void:
	_attach(api)
	_join_auth.configure_host(password)
	_admit_peer = admit_peer
	_forget_peer = forget_peer
	_limited = limited
	handshake.configure(limited)
	_api.auth_callback = _accept_proof
	_api.peer_authenticating.connect(_offer_version)
	_api.peer_authentication_failed.connect(_authentication_failed)
	if _limited:
		_api.peer_connected.connect(_joined)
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
	read_password: Callable
) -> void:
	_attach(api)
	handshake.configure(false)
	var key := _load_key(host if "://" in host else host.to_lower(), port, key_path_override)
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
	if _api.peer_connected.is_connected(_joined):
		_api.peer_connected.disconnect(_joined)
		_api.peer_disconnected.disconnect(_disconnected)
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


func _joined(peer_id: int) -> void:
	handshake.log_peer(peer_id, "joined")


func _disconnected(peer_id: int) -> void:
	handshake.log_peer(peer_id, "disconnected")


func disconnect_for_rejoin(peer_id: int) -> void:
	_api.disconnect_peer(peer_id)
	_disconnected(peer_id)


func _authentication_failed(peer_id: int) -> void:
	_challenges.erase(peer_id)
	handshake.authentication_failed(peer_id)
	handshake.rejected.erase(peer_id)
	_forget_peer.call(peer_id)


func _offer_version(peer_id: int) -> void:
	if _limited:
		if not _auth_open(1):
			handshake.log_peer(peer_id, "connected")
			handshake.reject(_api, peer_id, "admission limit reached")
			_api.disconnect_peer.call_deferred(peer_id)
			return
		_auth_tokens -= 1.0
		_api.refuse_new_connections = not _auth_open()
	handshake.offer(_api, peer_id)


func _load_key(host: String, port: int, key_path_override: String) -> CryptoKey:
	var endpoint := "[%s]:%d" % [host, port]
	var path := KEY_DIR.path_join(endpoint.sha256_text() + ".key")
	if not key_path_override.is_empty():
		path = key_path_override
	var key := CryptoKey.new()
	if FileAccess.file_exists(path):
		return key if key.load(path) == OK else null
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return null
	var lock := path + ".lock"
	var modified := FileAccess.get_modified_time(lock)
	if modified > 0 and Time.get_unix_time_from_system() - modified > KEY_LOCK_SECONDS:
		DirAccess.remove_absolute(lock)
	if DirAccess.make_dir_absolute(lock) != OK:
		return key if FileAccess.file_exists(path) and key.load(path) == OK else null
	key = _create_key(path)
	DirAccess.remove_absolute(lock)
	return key


func _create_key(path: String) -> CryptoKey:
	var key := CryptoKey.new()
	if FileAccess.file_exists(path):
		return key if key.load(path) == OK else null
	key = _crypto.generate_rsa(2048)
	if key == null:
		return null
	var temporary := "%s.%d.tmp" % [path, OS.get_process_id()]
	if key.save(temporary) == OK and DirAccess.rename_absolute(temporary, path) == OK:
		return key
	DirAccess.remove_absolute(temporary)
	return null


func _respond_to_challenge(peer_id: int, data: PackedByteArray) -> void:
	if peer_id == 1 and not handshake.handle_client_message(_api, peer_id, data):
		_join_auth.respond(_api, peer_id, data)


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
	if proof.size() > 1 and proof[0] == JoinAuthentication.NAMED_PROOF:
		var name_end := 2 + proof[1]
		if name_end >= proof.size() or proof[1] > MAX_NAME_LENGTH * 4:
			handshake.reject(_api, peer_id, "invalid name field")
			return
		username = clean_name(proof.slice(2, name_end).get_string_from_utf8())
		proof = proof.slice(name_end)
	_admit_verified(peer_id, proof, challenge, username, message["choice"])


func _admit_verified(
	peer_id: int,
	proof: PackedByteArray,
	challenge: PackedByteArray,
	username: String,
	choice: Dictionary
) -> void:
	var identity := ""
	if proof != PackedByteArray([0]):
		identity = _identify(proof, challenge, username)
		if identity.is_empty():
			handshake.reject(_api, peer_id, "invalid identity proof")
			return
	if not _admit_peer.call(peer_id, username, identity, choice):
		handshake.reject(
			_api, peer_id, "all starting islands are occupied or reserved", JoinHandshake.NO_HOME
		)
		_forget_peer.call(peer_id)
		return
	_challenges.erase(peer_id)
	_api.complete_auth(peer_id)


func _identify(proof: PackedByteArray, challenge: PackedByteArray, username: String) -> String:
	if proof.size() <= SIGNATURE_BYTES or proof.size() > MAX_PROOF_BYTES:
		return ""
	var signature_at := proof.size() - SIGNATURE_BYTES
	var key := CryptoKey.new()
	if key.load_from_string(proof.slice(0, signature_at).get_string_from_utf8(), true) != OK:
		return ""
	var signature := proof.slice(signature_at)
	var digest := JoinAuthentication.identity_digest(challenge, username)
	if not _crypto.verify(HashingContext.HASH_SHA256, digest, signature, key):
		return ""
	return key.save_to_string(true).sha256_text()


static func clean_name(value: String) -> String:
	return value.strip_escapes().strip_edges().left(MAX_NAME_LENGTH)
