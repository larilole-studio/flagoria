extends Node

signal invite_rows_changed
signal invite_issued(username: String, code: String)
signal invite_error(message: String)

const DeviceJoin = preload("res://Scripts/net/device_join.gd")
const PROOF_BYTES := 32
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const MAX_LIFETIME_SECONDS := 365 * 24 * 60 * 60

var _crypto := Crypto.new()
var _entries := {}
var _remote_rows: Array[Dictionary] = []
var _device_join: DeviceJoin
var _invitable_username: Callable
var _player_rows: Callable
@onready var _sessions := get_parent()


func _init(device_join: DeviceJoin, invitable_username: Callable, player_rows: Callable) -> void:
	_device_join = device_join
	_invitable_username = invitable_username
	_player_rows = player_rows


func request_invite_rows() -> void:
	if multiplayer.is_server():
		invite_rows_changed.emit()
	else:
		_request_rows.rpc_id(1)


func request_issue_invite(username: String, expires_in_seconds: int) -> void:
	if multiplayer.is_server():
		_issue_for(1, username, expires_in_seconds)
	else:
		_request_issue.rpc_id(1, username, expires_in_seconds)


func request_revoke_invite(username: String) -> void:
	if multiplayer.is_server():
		_revoke_for(1, username)
	else:
		_request_revoke.rpc_id(1, username)


func invite_rows() -> Array[Dictionary]:
	if not _sessions.is_admin(multiplayer.get_unique_id()):
		return []
	return _build_rows() if multiplayer.is_server() else _remote_rows.duplicate(true)


func publish_rows() -> void:
	if not multiplayer.is_server():
		return
	var rows := _build_rows()
	for peer_id in multiplayer.get_peers():
		if _sessions.is_admin(peer_id):
			_receive_rows.rpc_id(peer_id, rows)
	invite_rows_changed.emit()


@rpc("any_peer", "reliable", "call_remote")
func _request_rows() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and _sessions.is_admin(sender):
		_receive_rows.rpc_id(sender, _build_rows())


@rpc("any_peer", "reliable", "call_remote")
func _request_issue(username: String, expires_in_seconds: int) -> void:
	if multiplayer.is_server():
		_issue_for(multiplayer.get_remote_sender_id(), username, expires_in_seconds)


@rpc("any_peer", "reliable", "call_remote")
func _request_revoke(username: String) -> void:
	if multiplayer.is_server():
		_revoke_for(multiplayer.get_remote_sender_id(), username)


@rpc("authority", "reliable", "call_remote")
func _receive_rows(rows: Array[Dictionary]) -> void:
	_remote_rows = rows
	invite_rows_changed.emit()


@rpc("authority", "reliable", "call_remote")
func _receive_code(username: String, encrypted: PackedByteArray) -> void:
	var code := _device_join.decrypt_invite_code(encrypted)
	if not code.is_empty():
		invite_issued.emit(username, code)


@rpc("authority", "reliable", "call_remote")
func _receive_error(message: String) -> void:
	invite_error.emit(message)


func _build_rows() -> Array[Dictionary]:
	var players: Dictionary = _player_rows.call()
	for username in _entries:
		if not players.has(username):
			players[username] = {
				"username": _entries[username]["display_name"], "online": false, "bound": false
			}
	var keys := players.keys()
	keys.sort()
	var rows: Array[Dictionary] = []
	for username in keys:
		rows.append(players[username].merged(_status(username)))
	return rows


func _issue_for(peer_id: int, raw_name: String, expires_in_seconds: int) -> void:
	if not _sessions.is_admin(peer_id):
		_error_for(peer_id, "Only admins can issue invites.")
		return
	var display_name := DeviceJoin.clean_name(raw_name)
	var username: String = _invitable_username.call(display_name)
	if username.is_empty():
		_error_for(peer_id, "Enter a player username.")
		return
	var previous: Dictionary = _entries.get(username, {})
	var code := _issue(username, display_name, expires_in_seconds)
	if code.is_empty():
		_error_for(peer_id, "Could not issue an invite with that expiry.")
		return
	if peer_id == 1:
		invite_issued.emit(display_name, code)
	else:
		var encrypted := _device_join.encrypt_invite_code(peer_id, code)
		if encrypted.is_empty():
			if previous.is_empty():
				revoke(username)
			else:
				_entries[username] = previous
			_error_for(peer_id, "Could not deliver the invite to this device.")
		else:
			_receive_code.rpc_id(peer_id, display_name, encrypted)
	publish_rows()


func _revoke_for(peer_id: int, raw_name: String) -> void:
	if not _sessions.is_admin(peer_id):
		_error_for(peer_id, "Only admins can revoke invites.")
		return
	var username: String = _invitable_username.call(raw_name)
	if not username.is_empty():
		revoke(username)
		publish_rows()


func _error_for(peer_id: int, message: String) -> void:
	if peer_id == 1:
		invite_error.emit(message)
	else:
		_receive_error.rpc_id(peer_id, message)


func _issue(username: String, display_name: String, expires_in_seconds: int) -> String:
	if expires_in_seconds < 0 or expires_in_seconds > MAX_LIFETIME_SECONDS:
		return ""
	var random := _crypto.generate_random_bytes(16)
	if random.size() != 16:
		return ""
	var code := "FLAG"
	for index in random.size():
		if index % 4 == 0:
			code += "-"
		code += ALPHABET[random[index] % ALPHABET.length()]
	_entries[username] = {
		"display_name": display_name,
		"verifier": code.sha256_text(),
		"expires_at": 0 if expires_in_seconds == 0 else _now() + expires_in_seconds,
	}
	return code


func revoke(username: String) -> void:
	_entries.erase(username)


func _status(username: String) -> Dictionary:
	var entry: Dictionary = _entries.get(username, {})
	var expiry := int(entry.get("expires_at", 0))
	return {
		"has_invite": not entry.is_empty() and (expiry == 0 or expiry > _now()),
		"expires_at": expiry
	}


func matches(username: String, proof: PackedByteArray, context: PackedByteArray) -> bool:
	if proof.size() != PROOF_BYTES or not _status(username)["has_invite"]:
		return false
	var verifier: String = _entries[username]["verifier"]
	return _crypto.constant_time_compare(proof, _mac(verifier.hex_decode(), context))


func load_entries(entries: Dictionary) -> void:
	_entries.clear()
	for username in entries:
		var entry: Variant = entries[username]
		if not username is String or not entry is Dictionary:
			continue
		if username.is_empty() or username != DeviceJoin.clean_name(username).to_lower():
			continue
		var verifier: Variant = entry.get("verifier")
		var expiry: Variant = entry.get("expires_at")
		if (
			verifier is String
			and verifier.length() == 64
			and verifier.is_valid_hex_number()
			and verifier[0] in "0123456789abcdef"
			and (expiry is int or expiry is float)
			and expiry >= 0
			and expiry < (1 << 53)
		):
			var raw_name: Variant = entry.get("display_name")
			var display_name: String = (
				DeviceJoin.clean_name(raw_name) if raw_name is String else username
			)
			_entries[username] = {
				"display_name": display_name if display_name.to_lower() == username else username,
				"verifier": verifier,
				"expires_at": int(expiry),
			}


func save_entries() -> Dictionary:
	return _entries.duplicate(true)


func _mac(verifier: PackedByteArray, context: PackedByteArray) -> PackedByteArray:
	return _crypto.hmac_digest(HashingContext.HASH_SHA256, verifier, context)


static func _now() -> int:
	return int(Time.get_unix_time_from_system())
