extends RefCounted

signal join_rejected(message: String)

const JoinAuthentication = preload("res://Scripts/net/join_authentication.gd")
const VERSION_OFFER := "Flagoria build "
const VERSION_MISMATCH := 5
const NO_HOME := 6
const NAME_REJECTED := 7
const INVITE_REQUIRED := 8
const VERSION_SETTING := "application/config/version"
const VERSION_LIMIT := 64

var rejected := {}
var _dedicated := false
var _build_version := ""
var _server_version := ""


func configure(dedicated: bool) -> void:
	_dedicated = dedicated
	_build_version = str(ProjectSettings.get_setting(VERSION_SETTING))
	if dedicated and not OS.get_environment("FLAGORIA_BUILD_VERSION").is_empty():
		_build_version = OS.get_environment("FLAGORIA_BUILD_VERSION")
	_server_version = ""


func offer(api: SceneMultiplayer, peer_id: int) -> void:
	log_peer(peer_id, "connected")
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
		join_rejected.emit("No starting islands are available. Look for another world.")
	elif data == PackedByteArray([INVITE_REQUIRED]):
		join_rejected.emit("Enter a valid invite code for this player name.")
	elif data == PackedByteArray([NAME_REJECTED]):
		join_rejected.emit("This player name is in use or belongs to another device.")
	elif data == PackedByteArray([JoinAuthentication.PASSWORD_REJECTED]):
		join_rejected.emit("Wrong password. Try again.")
	else:
		return false
	return true


func check_version(api: SceneMultiplayer, peer_id: int, data: PackedByteArray) -> bool:
	if data == _build_version.to_utf8_buffer():
		return true
	reject(
		api,
		peer_id,
		"server version %s, client version %s" % [_build_version, _reported_version(data)],
		VERSION_MISMATCH
	)
	return false


static func _reported_version(bytes: PackedByteArray) -> String:
	if bytes.is_empty() or bytes.size() > VERSION_LIMIT:
		return "unknown"
	var version := bytes.get_string_from_ascii()
	if version == "dev":
		return version
	var pattern := RegEx.create_from_string("^v?[0-9]+\\.[0-9]+\\.[0-9]+(?:-test\\.[0-9]+)?\\z")
	return version if pattern.search(version) != null else "unknown"


func reject(api: SceneMultiplayer, peer_id: int, reason: String, reply := 0) -> void:
	rejected[peer_id] = true
	log_peer(peer_id, "rejected: " + reason)
	if reply != 0:
		api.send_auth(peer_id, PackedByteArray([reply]))


func authentication_failed(peer_id: int) -> void:
	if not rejected.has(peer_id):
		log_peer(peer_id, "rejected: authentication did not complete")
	log_peer(peer_id, "disconnected")


func log_peer(peer_id: int, event: String) -> void:
	if _dedicated:
		print("Dedicated peer %d %s" % [peer_id, event])
