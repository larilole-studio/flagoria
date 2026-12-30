extends RefCounted

const JoinAppearance = preload("res://Scripts/net/join_appearance.gd")
const CHALLENGE_BYTES := 32
const PASSWORD_PROOF_BYTES := 32
const PASSWORD_REQUIRED := 1
const PASSWORD_REJECTED := 2
const NAMED_PROOF := 0

var _crypto: Crypto
var _server_password_key := PackedByteArray()
var _read_join_password := Callable()
var _key: CryptoKey
var _join_name := ""
var _join_appearance := {}


func _init(crypto: Crypto) -> void:
	_crypto = crypto


func configure_host(password: String) -> void:
	_server_password_key = (
		password.sha256_buffer() if not password.is_empty() else PackedByteArray()
	)


func configure_client(
	key: CryptoKey, username: String, appearance: Dictionary, read_password: Callable
) -> void:
	_key = key
	_join_name = username
	_join_appearance = appearance.duplicate()
	_read_join_password = read_password


func new_challenge() -> PackedByteArray:
	var challenge := _crypto.generate_random_bytes(CHALLENGE_BYTES)
	if not _server_password_key.is_empty():
		challenge.append(PASSWORD_REQUIRED)
	return challenge


func respond(api: SceneMultiplayer, peer_id: int, challenge: PackedByteArray) -> void:
	var protected := (
		challenge.size() == CHALLENGE_BYTES + 1 and challenge[CHALLENGE_BYTES] == PASSWORD_REQUIRED
	)
	if peer_id != 1 or (not protected and challenge.size() != CHALLENGE_BYTES):
		api.disconnect_peer(peer_id)
		return
	var proof := PackedByteArray([0])
	if _key != null:
		var signature := _crypto.sign(
			HashingContext.HASH_SHA256, identity_digest(challenge, _join_name), _key
		)
		proof = _key.save_to_string(true).to_utf8_buffer()
		proof.append_array(signature)
	if not _join_name.is_empty():
		var name_bytes := _join_name.to_utf8_buffer()
		var named := PackedByteArray([NAMED_PROOF, name_bytes.size()])
		named.append_array(name_bytes)
		named.append_array(proof)
		proof = named
	var response := JoinAppearance.wrap(proof, _join_appearance)
	if protected:
		var password: String = _read_join_password.call() if _read_join_password.is_valid() else ""
		var password_proof := _password_proof(password.sha256_buffer(), challenge)
		password_proof.append_array(response)
		response = password_proof
	if api.send_auth(peer_id, response) == OK:
		api.complete_auth(peer_id)


func check_password(
	api: SceneMultiplayer, peer_id: int, challenge: PackedByteArray, response: PackedByteArray
) -> Variant:
	if _server_password_key.is_empty():
		return response
	var expected := _password_proof(_server_password_key, challenge)
	if (
		response.size() <= PASSWORD_PROOF_BYTES
		or not _crypto.constant_time_compare(expected, response.slice(0, PASSWORD_PROOF_BYTES))
	):
		api.send_auth(peer_id, PackedByteArray([PASSWORD_REJECTED]))
		return null
	return response.slice(PASSWORD_PROOF_BYTES)


func _password_proof(key: PackedByteArray, challenge: PackedByteArray) -> PackedByteArray:
	return _crypto.hmac_digest(HashingContext.HASH_SHA256, key, challenge)


static func identity_digest(challenge: PackedByteArray, username: String) -> PackedByteArray:
	return ("Flagoria resume 1:" + challenge.hex_encode() + username).sha256_buffer()
