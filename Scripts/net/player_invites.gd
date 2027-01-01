extends Node

signal invite_rows_changed
signal invite_issued(username: String, code: String)
signal invite_error(message: String)

const SessionAuth = preload("res://Scripts/net/session_auth.gd")
const DeviceJoin = preload("res://Scripts/net/device_join.gd")
const JoinHandshake = preload("res://Scripts/net/join_handshake.gd")
const OwnedState = preload("res://Scripts/net/owned_state.gd")
const PROOF_BYTES := 32
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const MAX_LIFETIME_SECONDS := 365 * 24 * 60 * 60

var require_invite := false
var _crypto := Crypto.new()
var _entries := {}
var _remote_rows: Array[Dictionary] = []
var _device_join: DeviceJoin
var _auth: SessionAuth
var _names: Dictionary
var _owners: Dictionary
var _offline: Dictionary
var _admin_profiles: Array[String]
var _pending: Dictionary[int, Dictionary] = {}
@onready var _sessions := get_parent()


func _init(auth: SessionAuth) -> void:
	name = "PlayerInvites"
	_auth = auth
	_device_join = auth.device_join


func install(
	sessions: Node,
	names: Dictionary,
	owners: Dictionary,
	offline: Dictionary,
	admins: Array[String]
) -> void:
	_names = names
	_owners = owners
	_offline = offline
	_admin_profiles = admins
	sessions.add_child(self)
	sessions.names_changed.connect(publish_rows)


func set_admin(profile: String, enabled: bool) -> bool:
	if not multiplayer.is_server() or profile.is_empty():
		return false
	if enabled and profile not in _admin_profiles:
		_admin_profiles.append(profile)
	elif not enabled:
		_admin_profiles.erase(profile)
	return true


func load_state(save: WorldSave) -> void:
	_pending.clear()
	_auth.username_bindings.assign(save.known_username_bindings() if save != null else {})
	load_entries(save.player_invites if save != null else {})


func capture_state(save: WorldSave) -> void:
	save.username_bindings.assign(_auth.username_bindings)
	save.player_invites = save_entries()


func authorize(
	peer_id: int,
	display_name: String,
	identity: String,
	active_profile: bool,
	invite: Dictionary,
	replacing_peer := 0
) -> int:
	var username := display_name.to_lower()
	if (
		not username.is_empty()
		and (identity.is_empty() or (active_profile and replacing_peer == 0))
	):
		return JoinHandshake.NAME_REJECTED
	for other: int in _names:
		if (
			other != replacing_peer
			and (other != 1 or _sessions.has_local_host)
			and _names[other].to_lower() == username
		):
			return JoinHandshake.NAME_REJECTED
	if not _permitted(username, identity, invite):
		if not invite.is_empty() and _auth.username_bindings.get(username) == identity:
			return 0
		return (
			JoinHandshake.INVITE_REQUIRED
			if require_invite or not invite.is_empty()
			else JoinHandshake.NAME_REJECTED
		)
	if not invite.is_empty():
		_pending[peer_id] = invite
	return 0


func can_spawn(peer_id: int, display_name: String, identity: String) -> bool:
	return _permitted(display_name.to_lower(), identity, _pending.get(peer_id, {}))


func progress_slot(
	peer_id: int, display_name: String, identity: String, seats: Dictionary, slots: Dictionary
) -> String:
	var username := display_name.to_lower()
	if _pending.has(peer_id) and _offline.get(username) is Dictionary:
		return username
	return OwnedState.progress_slot(_offline, seats, slots, identity, display_name)


func finish_admission(peer_id: int, display_name: String, identity: String) -> void:
	if display_name.is_empty():
		if not require_invite and _can_bootstrap("", identity):
			_admin_profiles.append(identity)
		return
	var username := display_name.to_lower()
	var previous: String = _auth.username_bindings.get(username, "")
	if previous != identity and previous in _admin_profiles:
		_admin_profiles.erase(previous)
		if identity not in _admin_profiles:
			_admin_profiles.append(identity)
	if _can_bootstrap(username, identity):
		_admin_profiles.append(identity)
	_auth.username_bindings[username] = identity
	var record: Variant = _offline.get(username)
	if record is Dictionary:
		record["identity"] = identity
	if _pending.erase(peer_id):
		revoke(username)


func forget(peer_id: int) -> void:
	_pending.erase(peer_id)
	_device_join.forget(peer_id)


func _permitted(username: String, identity: String, invite: Dictionary) -> bool:
	if username.is_empty():
		return not require_invite
	if not invite.is_empty():
		return matches(username, invite["proof"], invite["context"])
	var previous: Variant = _offline.get(username)
	if _auth.username_bindings.has(username):
		return _auth.username_bindings[username] == identity
	if previous is Dictionary:
		return previous.get("identity", "") == identity
	var existing_admin := (
		identity in _admin_profiles and identity not in _auth.username_bindings.values()
	)
	return not require_invite or existing_admin or _can_bootstrap(username, identity)


func _can_bootstrap(username: String, identity: String) -> bool:
	if _sessions.has_local_host or identity.is_empty() or not _admin_profiles.is_empty():
		return false
	var record: Variant = _offline.get(username)
	var existing_profile: bool = (
		_offline.is_empty()
		or _offline.get(identity) is Dictionary
		or (record is Dictionary and record.get("identity", "") == identity)
	)
	return (
		_auth.username_bindings.get(username) == identity
		or (_auth.username_bindings.is_empty() and existing_profile)
	)


func _invitable_username(raw_name: String) -> String:
	var username := SessionAuth.clean_name(raw_name).to_lower()
	return (
		""
		if _sessions.has_local_host and username == str(_names.get(1, "")).to_lower()
		else username
	)


func _player_rows() -> Dictionary:
	var rows := {}
	for username in _auth.username_bindings:
		rows[username] = {"username": username, "online": false, "bound": true}
	for peer_id in _names:
		if _owners.has(peer_id):
			var display_name: String = _names[peer_id]
			rows[display_name.to_lower()] = {
				"username": display_name, "online": true, "bound": true
			}
	return rows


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
	var players: Dictionary = _player_rows()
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
	var display_name := SessionAuth.clean_name(raw_name)
	var username: String = _invitable_username(display_name)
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
	var username: String = _invitable_username(raw_name)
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
		if username.is_empty() or username != SessionAuth.clean_name(username).to_lower():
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
				SessionAuth.clean_name(raw_name) if raw_name is String else username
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
