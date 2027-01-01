extends RefCounted

signal join_rejected(message: String)

const JoinAuthentication = preload("res://Scripts/net/join_authentication.gd")
const VERSION_OFFER := "Flagoria build "
const VERSION_MISMATCH := 5
const NO_HOME := 6
const NAME_REJECTED := 7
const INVITE_REQUIRED := 8
const IDENTITY_REQUIRED := 9
const VERSION_SETTING := "application/config/version"
const VERSION_LIMIT := 64

var rejected := {}
var _dedicated := false
var _build_version := ""
var _logged_build := ""
var _server_version := ""
var _connected_at: Dictionary[int, int] = {}


func configure(dedicated: bool) -> void:
	_dedicated = dedicated
	_build_version = str(ProjectSettings.get_setting(VERSION_SETTING))
	if dedicated and not OS.get_environment("FLAGORIA_BUILD_VERSION").is_empty():
		_build_version = OS.get_environment("FLAGORIA_BUILD_VERSION")
	_logged_build = _version_for_log(_build_version) if dedicated else ""
	_server_version = ""
	_connected_at.clear()


func offer(api: SceneMultiplayer, peer_id: int) -> void:
	api.send_auth(peer_id, (VERSION_OFFER + _build_version).to_utf8_buffer())


func handle_client_message(api: SceneMultiplayer, peer_id: int, data: PackedByteArray) -> bool:
	var prefix := VERSION_OFFER.to_utf8_buffer()
	if data.size() <= prefix.size() + VERSION_LIMIT and data.slice(0, prefix.size()) == prefix:
		_server_version = data.slice(prefix.size()).get_string_from_ascii().strip_escapes()
		if not _server_version.is_empty():
			api.send_auth(peer_id, _build_version.to_utf8_buffer())
			return true
	if _server_version.is_empty():
		join_rejected.emit("Server didn't report a compatible build version.")
	elif data == PackedByteArray([VERSION_MISMATCH]):
		join_rejected.emit(
			"Server runs version %s, you have %s." % [_server_version, _build_version]
		)
	elif data == PackedByteArray([NO_HOME]):
		join_rejected.emit("All starting islands are occupied or reserved. Try again later.")
	elif data == PackedByteArray([INVITE_REQUIRED]):
		join_rejected.emit("Enter a valid invite code for this player name.")
	elif data == PackedByteArray([NAME_REJECTED]):
		join_rejected.emit("This player name is in use or belongs to another device.")
	elif data == PackedByteArray([IDENTITY_REQUIRED]):
		join_rejected.emit("This server requires a verified device identity.")
	elif data == PackedByteArray([JoinAuthentication.PASSWORD_REJECTED]):
		join_rejected.emit("Wrong password. Try again.")
	else:
		return false
	return true


func check_version(api: SceneMultiplayer, peer_id: int, data: PackedByteArray) -> bool:
	if data == _build_version.to_utf8_buffer():
		return true
	reject(api, peer_id, "build version mismatch", VERSION_MISMATCH)
	return false


static func _version_for_log(version: String) -> String:
	if version.length() > VERSION_LIMIT:
		return "unknown"
	if version == "dev":
		return version
	var pattern := RegEx.create_from_string("^v[0-9]+\\.[0-9]+\\.[0-9]+(?:-test\\.[0-9]+)?\\z")
	return version if pattern.search(version) != null else "unknown"


func reject(api: SceneMultiplayer, peer_id: int, reason: String, reply := 0) -> void:
	rejected[peer_id] = true
	log_peer(peer_id, "rejected: " + reason)
	if reply != 0:
		api.send_auth(peer_id, PackedByteArray([reply]))


func authentication_failed(peer_id: int) -> void:
	var was_rejected := rejected.erase(peer_id)
	if not was_rejected:
		log_peer(peer_id, "rejected: authentication did not complete")
	disconnected(peer_id, "join_rejected" if was_rejected else "authentication_incomplete")


func connected(peer_id: int) -> void:
	if _dedicated:
		_connected_at[peer_id] = Time.get_ticks_msec()
		log_peer(peer_id, "connected")


func admitted(peer_id: int, slot: int) -> void:
	if _connected_at.has(peer_id):
		log_peer(peer_id, "joined: slot=%d build=%s" % [slot, _logged_build])


func disconnected(peer_id: int, reason: String) -> void:
	if not _connected_at.has(peer_id):
		return
	var elapsed_ms := Time.get_ticks_msec() - _connected_at[peer_id]
	_connected_at.erase(peer_id)
	log_peer(peer_id, "disconnected: reason=%s session_ms=%d" % [reason, elapsed_ms])


func server_stopping() -> void:
	for peer_id: int in _connected_at.keys():
		disconnected(peer_id, "server_shutdown")


func log_peer(peer_id: int, event: String) -> void:
	if _dedicated:
		print("Dedicated peer %d %s" % [peer_id, event])
