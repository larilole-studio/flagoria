extends RefCounted

const KEY_DIR := "user://multiplayer-identities"
const DEVICE_KEY_PATH := KEY_DIR + "/device.key"
const KEY_LOCK_SECONDS := 30
const RSA_BYTES := 256
const MAX_PROOF_BYTES := 1024


static func load_or_create(host: String, port: int, override_path: String) -> CryptoKey:
	var endpoint := "[%s]:%d" % [host, port]
	var legacy := KEY_DIR.path_join(endpoint.sha256_text() + ".key")
	var path := override_path
	if path.is_empty():
		path = legacy if FileAccess.file_exists(legacy) else DEVICE_KEY_PATH
	return _load_or_create_at(path)


static func prepare() -> void:
	if not FileAccess.file_exists(DEVICE_KEY_PATH):
		_load_or_create_at(DEVICE_KEY_PATH)


static func _load_or_create_at(path: String) -> CryptoKey:
	if FileAccess.file_exists(path):
		return _load_key(path)
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return null
	var lock := path + ".lock"
	var modified := FileAccess.get_modified_time(lock)
	if modified > 0 and Time.get_unix_time_from_system() - modified > KEY_LOCK_SECONDS:
		DirAccess.remove_absolute(lock)
	if DirAccess.make_dir_absolute(lock) != OK:
		return _load_key(path) if FileAccess.file_exists(path) else null
	var key := _create_key(path)
	DirAccess.remove_absolute(lock)
	return key


static func _load_key(path: String) -> CryptoKey:
	var key := CryptoKey.new()
	return key if key.load(path) == OK else null


static func _create_key(path: String) -> CryptoKey:
	if FileAccess.file_exists(path):
		return _load_key(path)
	var key := Crypto.new().generate_rsa(2048)
	if key == null:
		return null
	var temporary := "%s.%d.tmp" % [path, OS.get_process_id()]
	if key.save(temporary) == OK:
		var mode := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER
		var permission_error := FileAccess.set_unix_permissions(temporary, mode)
		if (
			permission_error in [OK, ERR_UNAVAILABLE]
			and DirAccess.rename_absolute(temporary, path) == OK
		):
			return key
	DirAccess.remove_absolute(temporary)
	return null


static func sign(key: CryptoKey, challenge: PackedByteArray, username: String) -> PackedByteArray:
	var proof := key.save_to_string(true).to_utf8_buffer()
	proof.append_array(
		Crypto.new().sign(HashingContext.HASH_SHA256, _digest(challenge, username), key)
	)
	return proof


static func verified_public_key(
	proof: PackedByteArray, challenge: PackedByteArray, username: String
) -> CryptoKey:
	if proof.size() <= RSA_BYTES or proof.size() > MAX_PROOF_BYTES:
		return null
	var signature_at := proof.size() - RSA_BYTES
	var key := CryptoKey.new()
	if key.load_from_string(proof.slice(0, signature_at).get_string_from_utf8(), true) != OK:
		return null
	var signature := proof.slice(signature_at)
	var digest := _digest(challenge, username)
	if not Crypto.new().verify(HashingContext.HASH_SHA256, digest, signature, key):
		return null
	return key


static func fingerprint(key: CryptoKey) -> String:
	return key.save_to_string(true).sha256_text()


static func _digest(challenge: PackedByteArray, username: String) -> PackedByteArray:
	return ("Flagoria resume 1:" + challenge.hex_encode() + username).sha256_buffer()
