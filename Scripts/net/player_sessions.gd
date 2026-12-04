extends Node
## Matches a returning client to host-owned progress using a signed join challenge.

const OwnedState = preload("res://Scripts/net/owned_state.gd")
const CHALLENGE_BYTES := 32
const SIGNATURE_BYTES := 256
const MAX_PROOF_BYTES := 1024
const KEY_DIR := "user://multiplayer-identities"
const KEY_LOCK_SECONDS := 30

var key_path_override := ""
var _crypto := Crypto.new()
var _key: CryptoKey
var _challenges: Dictionary[int, PackedByteArray] = {}
var _identities: Dictionary[int, String] = {}
var _offline := {}
var _owners: Dictionary[int, int] = {}
var _next_owner := OwnedState.FIRST_DORMANT_OWNER
@onready var _inventory: Inventory = $"../Inventory"
@onready var _world: Node = $"../World"


func listen(peer: ENetMultiplayerPeer, port: int) -> Error:
	var api := multiplayer as SceneMultiplayer
	api.auth_callback = _accept_proof
	api.peer_authenticating.connect(_send_challenge)
	api.peer_authentication_failed.connect(_forget_peer)
	return peer.create_server(port)


func configure_client(host: String, port: int) -> void:
	var api := multiplayer as SceneMultiplayer
	_key = _load_key(host.to_lower(), port)
	api.auth_callback = _respond_to_challenge


func _exit_tree() -> void:
	var api := multiplayer as SceneMultiplayer
	if api != null and api.auth_callback in [_accept_proof, _respond_to_challenge]:
		api.auth_callback = Callable()


func _load_key(host: String, port: int) -> CryptoKey:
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


func _send_challenge(peer_id: int) -> void:
	var api := multiplayer as SceneMultiplayer
	var challenge := _crypto.generate_random_bytes(CHALLENGE_BYTES)
	_challenges[peer_id] = challenge
	api.send_auth(peer_id, challenge)


func _respond_to_challenge(peer_id: int, challenge: PackedByteArray) -> void:
	var api := multiplayer as SceneMultiplayer
	if peer_id != 1 or challenge.size() != CHALLENGE_BYTES:
		api.disconnect_peer(peer_id)
		return
	var proof := PackedByteArray([0])
	if _key != null:
		var signature := _crypto.sign(HashingContext.HASH_SHA256, _digest(challenge), _key)
		proof = _key.save_to_string(true).to_utf8_buffer()
		proof.append_array(signature)
	if api.send_auth(peer_id, proof) == OK:
		api.complete_auth(peer_id)


func _accept_proof(peer_id: int, proof: PackedByteArray) -> void:
	var api := multiplayer as SceneMultiplayer
	var challenge: PackedByteArray = _challenges.get(peer_id, PackedByteArray())
	_challenges.erase(peer_id)
	if (
		challenge.is_empty()
		or (proof != PackedByteArray([0]) and not _identify(peer_id, proof, challenge))
	):
		api.disconnect_peer(peer_id)
		return
	api.complete_auth(peer_id)


func _identify(peer_id: int, proof: PackedByteArray, challenge: PackedByteArray) -> bool:
	if proof.size() <= SIGNATURE_BYTES or proof.size() > MAX_PROOF_BYTES:
		return false
	var signature_at := proof.size() - SIGNATURE_BYTES
	var key := CryptoKey.new()
	if key.load_from_string(proof.slice(0, signature_at).get_string_from_utf8(), true) != OK:
		return false
	var signature := proof.slice(signature_at)
	if not _crypto.verify(HashingContext.HASH_SHA256, _digest(challenge), signature, key):
		return false
	var identity := key.save_to_string(true).sha256_text()
	# A second copy of an active profile joins as a fresh guest.
	if identity not in _identities.values():
		_identities[peer_id] = identity
	return true


static func _digest(challenge: PackedByteArray) -> PackedByteArray:
	return ("Flagoria resume 1:" + challenge.hex_encode()).sha256_buffer()


func identity_for(peer_id: int) -> String:
	return _identities.get(peer_id, "")


func load_progress(save: WorldSave) -> void:
	_offline = save.client_progress.duplicate(true) if save != null else {}
	_owners.clear()
	_next_owner = OwnedState.FIRST_DORMANT_OWNER
	if save == null:
		return
	var owners := OwnedState.saved_owners(save)
	for owner in owners:
		_next_owner = maxi(_next_owner, owner + 1)
	for record in _offline.values():
		if record is Dictionary:
			_next_owner = maxi(_next_owner, int(record.get("owner", 0)) + 1)
	var legacy := {}
	for owner in owners:
		if owner < OwnedState.FIRST_DORMANT_OWNER and not legacy.has(owner):
			legacy[owner] = _reserve_owner()
	OwnedState.replace_saved_owners(save, legacy)


func place_starting_castle(peer_id: int) -> Variant:
	if peer_id > 1:
		var previous := int(progress_for(peer_id).get("owner", 0))
		var owner := previous if previous >= OwnedState.FIRST_DORMANT_OWNER else _reserve_owner()
		_owners[peer_id] = owner
		if previous == owner:
			_rebind_owner(owner, peer_id)
	return StartCastle.place_for_peer(_world.get_node("worldMap"), peer_id)


func _reserve_owner() -> int:
	var owner := _next_owner
	_next_owner += 1
	return owner


func _rebind_owner(from: int, to: int) -> void:
	var map := _world.get_node("worldMap") as TileMap
	var changed := OwnedState.rebind_map(map, from, to)
	var soldiers := _world.get_node("Soldiers") as SoldierRequests
	soldiers._rebind_owner(from, to)
	if changed and not multiplayer.get_peers().is_empty():
		_receive_ownership.rpc(from, to)


@rpc("authority", "reliable", "call_remote")
func _receive_ownership(from: int, to: int) -> void:
	OwnedState.rebind_map(_world.get_node("worldMap"), from, to)


func progress_for(peer_id: int) -> Dictionary:
	var record: Variant = _offline.get(identity_for(peer_id), {})
	return record if record is Dictionary else {}


func taken_spawn_spots(except: Node) -> Array[Vector2]:
	## Where the living players other than except stand. Dead bodies have no
	## collision, so they do not take a spot.
	var taken: Array[Vector2] = []
	for child in _world.get_children():
		if child is CharacterBody2D and child != except:
			var health = child.get_node_or_null("Health")
			if health == null or not health.is_dead():
				taken.append(child.position)
	return taken


func initial_position(peer_id: int, fallback: Vector2, host_progress: Dictionary) -> Vector2:
	var record := host_progress if peer_id == 1 else progress_for(peer_id)
	if peer_id != 1 and not record.is_empty():
		_inventory.set_peer_balance(peer_id, PlayerSave.balance_of(record))
	var saved: Variant = PlayerSave.position_of(record)
	return saved if saved is Vector2 else fallback


func sync_to_peer(peer_id: int) -> void:
	if not progress_for(peer_id).is_empty():
		_receive_inventory.rpc_id(peer_id, _inventory.peer_balance(peer_id))


@rpc("authority", "reliable", "call_remote")
func _receive_inventory(balance: Vector2i) -> void:
	_inventory.restore_balance(balance)


func capture_save(save: WorldSave) -> void:
	if not multiplayer.is_server():
		return
	var progress := _offline.duplicate(true)
	for peer_id in _identities:
		var body := _world.get_node_or_null(str(peer_id)) as Node2D
		if body != null and _owners.has(peer_id):
			progress[identity_for(peer_id)] = _capture_peer(peer_id, body)
	save.client_progress = progress
	OwnedState.replace_saved_owners(save, _owners)


func remember_disconnect(peer_id: int, body: Node2D) -> void:
	var identity := identity_for(peer_id)
	if _owners.has(peer_id):
		if body != null and not identity.is_empty():
			_offline[identity] = _capture_peer(peer_id, body)
		_rebind_owner(peer_id, _owners[peer_id])
	_inventory.forget_peer_balance(peer_id)
	_forget_peer(peer_id)


func _forget_peer(peer_id: int) -> void:
	_challenges.erase(peer_id)
	_identities.erase(peer_id)
	_owners.erase(peer_id)


func _capture_peer(peer_id: int, body: Node2D) -> Dictionary:
	var balance := _inventory.peer_balance(peer_id)
	return {
		"position": [body.position.x, body.position.y],
		"wood": balance.x,
		"stone": balance.y,
		"owner": _owners[peer_id]
	}
