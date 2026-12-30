extends RefCounted

const DeviceKey = preload("res://Scripts/net/device_key.gd")
const JoinAppearance = preload("res://Scripts/net/join_appearance.gd")
const CHALLENGE_BYTES := 32
const AUTH_VERSION := 1
const MAX_NAME_LENGTH := 24
const NAMED_PROOF := 0
const INVITE_PROOF := 2
const INVITE_PROOF_BYTES := 32

var _api: SceneMultiplayer
var _authorize: Callable
var _forget_session: Callable
var _crypto := Crypto.new()
var _challenges: Dictionary[int, PackedByteArray] = {}
var _public_keys: Dictionary[int, CryptoKey] = {}
var _client_key: CryptoKey
var _join_name := ""
var _join_appearance := {}
var _invite_key := PackedByteArray()


func configure_host(api: SceneMultiplayer, authorize: Callable, forget_session: Callable) -> void:
	_api = api
	_authorize = authorize
	_forget_session = forget_session
	_api.auth_callback = _accept_proof
	_api.peer_authenticating.connect(_send_challenge)
	_api.peer_authentication_failed.connect(_forget_session)


func configure_client(
	api: SceneMultiplayer,
	host: String,
	port: int,
	key_path: String,
	username: String,
	appearance: Dictionary,
	invite_code: String
) -> void:
	_api = api
	var endpoint := host if "://" in host else host.to_lower()
	_client_key = DeviceKey.load_or_create(endpoint, port, key_path)
	_join_name = clean_name(username)
	_join_appearance = appearance.duplicate()
	invite_code = invite_code.strip_edges().to_upper()
	_invite_key = PackedByteArray() if invite_code.is_empty() else invite_code.sha256_buffer()
	_api.auth_callback = _respond_to_challenge


func detach() -> void:
	if _api == null:
		return
	if _api.auth_callback in [_accept_proof, _respond_to_challenge]:
		_api.auth_callback = Callable()
	if _api.peer_authenticating.is_connected(_send_challenge):
		_api.peer_authenticating.disconnect(_send_challenge)
	if _forget_session.is_valid() and _api.peer_authentication_failed.is_connected(_forget_session):
		_api.peer_authentication_failed.disconnect(_forget_session)
	_api = null


func forget(peer_id: int) -> void:
	_challenges.erase(peer_id)
	_public_keys.erase(peer_id)


func encrypt_invite_code(peer_id: int, code: String) -> PackedByteArray:
	var key := _public_keys.get(peer_id) as CryptoKey
	if key == null or code.is_empty():
		return PackedByteArray()
	return _crypto.encrypt(key, code.to_utf8_buffer())


func decrypt_invite_code(encrypted: PackedByteArray) -> String:
	if _client_key == null or encrypted.size() != DeviceKey.RSA_BYTES:
		return ""
	return _crypto.decrypt(_client_key, encrypted).get_string_from_utf8()


static func clean_name(value: String) -> String:
	return value.strip_escapes().strip_edges().left(MAX_NAME_LENGTH)


func _send_challenge(peer_id: int) -> void:
	var challenge := _crypto.generate_random_bytes(CHALLENGE_BYTES)
	_challenges[peer_id] = challenge
	_api.send_auth(peer_id, challenge + PackedByteArray([AUTH_VERSION]))


func _respond_to_challenge(peer_id: int, challenge: PackedByteArray) -> void:
	if peer_id == 1 and challenge == PackedByteArray([AUTH_VERSION]):
		_api.complete_auth(peer_id)
		return
	var legacy := challenge.size() == CHALLENGE_BYTES
	var versioned := challenge.size() == CHALLENGE_BYTES + 1 and challenge[-1] == AUTH_VERSION
	if peer_id != 1 or not (legacy or versioned):
		_api.disconnect_peer(peer_id)
		return
	var proof := _build_proof(challenge.slice(0, CHALLENGE_BYTES), versioned)
	if _api.send_auth(peer_id, JoinAppearance.wrap(proof, _join_appearance)) == OK and legacy:
		_api.complete_auth(peer_id)


func _build_proof(challenge: PackedByteArray, versioned: bool) -> PackedByteArray:
	var proof := PackedByteArray([0])
	if _client_key != null:
		proof = DeviceKey.sign(_client_key, challenge, _join_name)
	if _join_name.is_empty():
		return proof
	var invite := PackedByteArray()
	if versioned and _client_key != null and not _invite_key.is_empty():
		var context := _invite_context(challenge, _join_name, DeviceKey.fingerprint(_client_key))
		invite = _crypto.hmac_digest(HashingContext.HASH_SHA256, _invite_key, context)
	var name_bytes := _join_name.to_utf8_buffer()
	var prefix := INVITE_PROOF if not invite.is_empty() else NAMED_PROOF
	return PackedByteArray([prefix, name_bytes.size()]) + name_bytes + proof + invite


func _accept_proof(peer_id: int, proof: PackedByteArray) -> void:
	var challenge: PackedByteArray = _challenges.get(peer_id, PackedByteArray())
	_challenges.erase(peer_id)
	var join := _verify_proof(proof, challenge)
	if join.is_empty() or not _authorize.call(peer_id, join):
		_api.disconnect_peer(peer_id)
		return
	var key := join["key"] as CryptoKey
	if key != null:
		_public_keys[peer_id] = key
	if (
		_api.send_auth(peer_id, PackedByteArray([AUTH_VERSION])) != OK
		or _api.complete_auth(peer_id) != OK
	):
		_forget_session.call(peer_id)
		_api.disconnect_peer(peer_id)


func _verify_proof(proof: PackedByteArray, challenge: PackedByteArray) -> Dictionary:
	var message := JoinAppearance.unwrap(proof)
	if challenge.size() != CHALLENGE_BYTES or message.is_empty():
		return {}
	proof = message["proof"]
	var username := ""
	var invite_proof := PackedByteArray()
	if proof.size() > 1 and proof[0] in [NAMED_PROOF, INVITE_PROOF]:
		var name_end := 2 + proof[1]
		var has_invite := proof[0] == INVITE_PROOF
		var key_end := proof.size() - (INVITE_PROOF_BYTES if has_invite else 0)
		if name_end >= key_end or proof[1] > MAX_NAME_LENGTH * 4:
			return {}
		username = clean_name(proof.slice(2, name_end).get_string_from_utf8())
		if username.is_empty():
			return {}
		if has_invite:
			invite_proof = proof.slice(key_end)
		proof = proof.slice(name_end, key_end)
	var key: CryptoKey
	var identity := ""
	var invite := {}
	if proof != PackedByteArray([0]):
		key = DeviceKey.verified_public_key(proof, challenge, username)
		if key == null:
			return {}
		identity = DeviceKey.fingerprint(key)
	if not invite_proof.is_empty():
		invite = {"proof": invite_proof, "context": _invite_context(challenge, username, identity)}
	return {
		"username": username,
		"identity": identity,
		"key": key,
		"invite": invite,
		"choice": message["choice"]
	}


static func _invite_context(
	challenge: PackedByteArray, username: String, identity: String
) -> PackedByteArray:
	var context := (
		"Flagoria invite 1:%s:%s:%s" % [challenge.hex_encode(), username.to_lower(), identity]
	)
	return context.to_utf8_buffer()
