extends RefCounted

const DeviceKey = preload("res://Scripts/net/device_key.gd")
const INVITE_PROOF_BYTES := 32

var _crypto := Crypto.new()
var _public_keys: Dictionary[int, CryptoKey] = {}
var _client_key: CryptoKey
var _invite_key := PackedByteArray()


func configure_client(key: CryptoKey, invite_code: String) -> void:
	_client_key = key
	var normalized := invite_code.strip_edges().to_upper()
	_invite_key = PackedByteArray() if normalized.is_empty() else normalized.sha256_buffer()


func make_invite_proof(challenge: PackedByteArray, username: String) -> PackedByteArray:
	if _invite_key.is_empty() or _client_key == null:
		return PackedByteArray()
	var context := invite_context(challenge, username, DeviceKey.fingerprint(_client_key))
	return _crypto.hmac_digest(HashingContext.HASH_SHA256, _invite_key, context)


func remember(peer_id: int, key: CryptoKey) -> void:
	if key != null:
		_public_keys[peer_id] = key


func forget(peer_id: int) -> void:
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


static func invite_context(
	challenge: PackedByteArray, username: String, identity: String
) -> PackedByteArray:
	var context := (
		"Flagoria invite 1:%s:%s:%s" % [challenge.hex_encode(), username.to_lower(), identity]
	)
	return context.to_utf8_buffer()
