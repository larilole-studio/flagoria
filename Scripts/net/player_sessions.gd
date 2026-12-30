extends Node

signal names_changed
signal appearances_changed
signal join_password_rejected

const JoinAppearance = preload("res://Scripts/net/join_appearance.gd")
const OwnedState = preload("res://Scripts/net/owned_state.gd")
const CHALLENGE_BYTES := 32
const PASSWORD_PROOF_BYTES := 32
const PASSWORD_REQUIRED := 1
const PASSWORD_REJECTED := 2
const SIGNATURE_BYTES := 256
const MAX_PROOF_BYTES := 1024
const MAX_NAME_LENGTH := 24
const NAMED_PROOF := 0
const KEY_DIR := "user://multiplayer-identities"
const KEY_LOCK_SECONDS := 30
const CHART_CHUNKS_PER_MESSAGE := 128
const CHART_POSITION_TOLERANCE := 64

var key_path_override := ""
var local_chart := ExploredMap.new()
var island_homes: Array[Vector2i] = []
var has_local_host := true
var _crypto := Crypto.new()
var _server_password_key := PackedByteArray()
var _read_join_password := Callable()
var _key: CryptoKey
var _challenges: Dictionary[int, PackedByteArray] = {}
var _identities: Dictionary[int, String] = {}
var _offline := {}
var _progress_slots: Dictionary[int, String] = {}
var _names: Dictionary[int, String] = {}
var _appearances: Dictionary[int, Dictionary] = {}
var _admin_profiles: Array[String] = []
var _admin_peers := PackedInt32Array()
var _join_name := ""
var _join_appearance := {}
var _pending_appearances: Dictionary[int, Dictionary] = {}
var _owners: Dictionary[int, int] = {}
var _peer_charts: Dictionary[int, ExploredMap] = {}
var _joining_chart := {}
var _next_owner := OwnedState.FIRST_DORMANT_OWNER
@onready var _inventory: Inventory = $"../Inventory"
@onready var _world: Node = $"../World"
@onready var _chart: MapChart = $"../CanvasLayer1/MapChart"
@onready var _discovery: DiscoveryPoints = $"../Discovery"


func _ready() -> void:
	_chart.explored = local_chart
	_chart.cells_revealed.connect(_send_chart_sample)


func restore_local_chart(chunks: Dictionary) -> void:
	_chart.restore_chart(chunks)


func configure_host(password := "") -> void:
	_server_password_key = (
		password.sha256_buffer() if not password.is_empty() else PackedByteArray()
	)
	var api := multiplayer as SceneMultiplayer
	api.auth_callback = _accept_proof
	api.peer_authenticating.connect(_send_challenge)
	api.peer_authentication_failed.connect(_forget_peer)


func configure_client(
	host: String, port: int, username := "", appearance := {}, read_password := Callable()
) -> void:
	var api := multiplayer as SceneMultiplayer
	_join_name = clean_name(username)
	_join_appearance = appearance.duplicate()
	_read_join_password = read_password
	_key = _load_key(host if "://" in host else host.to_lower(), port)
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
	if not _server_password_key.is_empty():
		challenge.append(PASSWORD_REQUIRED)
	_challenges[peer_id] = challenge
	api.send_auth(peer_id, challenge)


func _respond_to_challenge(peer_id: int, challenge: PackedByteArray) -> void:
	var api := multiplayer as SceneMultiplayer
	if peer_id == 1 and challenge == PackedByteArray([PASSWORD_REJECTED]):
		join_password_rejected.emit()
		return
	var protected := (
		challenge.size() == CHALLENGE_BYTES + 1 and challenge[CHALLENGE_BYTES] == PASSWORD_REQUIRED
	)
	if peer_id != 1 or (not protected and challenge.size() != CHALLENGE_BYTES):
		api.disconnect_peer(peer_id)
		return
	var proof := PackedByteArray([0])
	if _key != null:
		var signature := _crypto.sign(
			HashingContext.HASH_SHA256, _digest(challenge, _join_name), _key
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


func _accept_proof(peer_id: int, proof: PackedByteArray) -> void:
	var api := multiplayer as SceneMultiplayer
	var challenge: PackedByteArray = _challenges.get(peer_id, PackedByteArray())
	_challenges.erase(peer_id)
	if challenge.is_empty():
		api.disconnect_peer(peer_id)
		return
	if not _server_password_key.is_empty():
		var expected := _password_proof(_server_password_key, challenge)
		if (
			proof.size() <= PASSWORD_PROOF_BYTES
			or not _crypto.constant_time_compare(expected, proof.slice(0, PASSWORD_PROOF_BYTES))
		):
			api.send_auth(peer_id, PackedByteArray([PASSWORD_REJECTED]))
			return
		proof = proof.slice(PASSWORD_PROOF_BYTES)
	var message := JoinAppearance.unwrap(proof)
	if message.is_empty():
		api.disconnect_peer(peer_id)
		return
	proof = message["proof"]
	var username := ""
	if proof.size() > 1 and proof[0] == NAMED_PROOF:
		var name_end := 2 + proof[1]
		if name_end >= proof.size() or proof[1] > MAX_NAME_LENGTH * 4:
			api.disconnect_peer(peer_id)
			return
		username = clean_name(proof.slice(2, name_end).get_string_from_utf8())
		proof = proof.slice(name_end)
	if proof != PackedByteArray([0]) and not _identify(peer_id, proof, challenge, username):
		api.disconnect_peer(peer_id)
		return
	if not username.is_empty():
		_names[peer_id] = username
	_pending_appearances[peer_id] = message["choice"]
	api.complete_auth(peer_id)


func _password_proof(key: PackedByteArray, challenge: PackedByteArray) -> PackedByteArray:
	return _crypto.hmac_digest(HashingContext.HASH_SHA256, key, challenge)


func _identify(
	peer_id: int, proof: PackedByteArray, challenge: PackedByteArray, username: String
) -> bool:
	if proof.size() <= SIGNATURE_BYTES or proof.size() > MAX_PROOF_BYTES:
		return false
	var signature_at := proof.size() - SIGNATURE_BYTES
	var key := CryptoKey.new()
	if key.load_from_string(proof.slice(0, signature_at).get_string_from_utf8(), true) != OK:
		return false
	var signature := proof.slice(signature_at)
	if not _crypto.verify(HashingContext.HASH_SHA256, _digest(challenge, username), signature, key):
		return false
	var identity := key.save_to_string(true).sha256_text()
	# A second copy of an active profile joins as a fresh guest.
	if identity not in _identities.values():
		_identities[peer_id] = identity
	return true


static func _digest(challenge: PackedByteArray, username: String) -> PackedByteArray:
	return ("Flagoria resume 1:" + challenge.hex_encode() + username).sha256_buffer()


static func clean_name(value: String) -> String:
	return value.strip_escapes().strip_edges().left(MAX_NAME_LENGTH)


func set_host_name(value: String) -> void:
	var host_name := clean_name(value)
	if host_name.is_empty():
		_names.erase(1)
	else:
		_names[1] = host_name


func name_for(peer_id: int) -> String:
	return _names.get(peer_id, "")


func appearance_for(owner: int) -> Dictionary:
	if _appearances.has(owner):
		return _appearances[owner].duplicate()
	return PlayerAppearance.fallback(owner)


func set_appearance(owner: int, color: String, emblem: String) -> bool:
	if not multiplayer.is_server() or (owner != 1 and not _owners.has(owner)):
		return false
	var choice := PlayerAppearance.validated({"color": color, "emblem": emblem})
	if choice.is_empty():
		return false
	if choice != _appearances.get(owner):
		_appearances[owner] = choice
		publish_roster()
		appearances_changed.emit()
	return true


func choose_initial_appearance(owner: int, requested: Dictionary) -> void:
	if owner <= 0 or not multiplayer.is_server() or _appearances.has(owner):
		return
	var choice := JoinAppearance.resolve(owner, requested, _appearances)
	set_appearance(owner, choice["color"], choice["emblem"])


func is_admin(peer_id: int) -> bool:
	if peer_id == 1:
		return true
	if multiplayer.is_server():
		return identity_for(peer_id) in _admin_profiles
	return peer_id in _admin_peers


func set_admin(peer_id: int, enabled: bool) -> bool:
	if not multiplayer.is_server():
		return false
	var profile := identity_for(peer_id)
	if profile.is_empty():
		return false
	if enabled and profile not in _admin_profiles:
		_admin_profiles.append(profile)
	elif not enabled:
		_admin_profiles.erase(profile)
	publish_roster(true)
	return true


func publish_roster(force := false) -> void:
	if _names.is_empty() and _admin_profiles.is_empty() and _appearances.is_empty() and not force:
		return
	var admins := PackedInt32Array()
	for peer_id in multiplayer.get_peers():
		if is_admin(peer_id):
			admins.append(peer_id)
	if not multiplayer.get_peers().is_empty():
		_receive_roster.rpc(_names, admins, _appearances)
	names_changed.emit()


@rpc("authority", "reliable", "call_remote")
func _receive_roster(names: Dictionary, admins: PackedInt32Array, appearances: Dictionary) -> void:
	_names.assign(names)
	_admin_peers = admins
	if _appearances != appearances:
		_appearances.assign(appearances)
		appearances_changed.emit()
	names_changed.emit()


func identity_for(peer_id: int) -> String:
	return _identities.get(peer_id, "")


func load_progress(save: WorldSave) -> void:
	_offline = save.client_progress.duplicate(true) if save != null else {}
	_admin_profiles.clear()
	if save != null:
		_admin_profiles.assign(save.admin_profiles)
	_appearances.clear()
	_owners.clear()
	_peer_charts.clear()
	_joining_chart.clear()
	_progress_slots.clear()
	_next_owner = OwnedState.FIRST_DORMANT_OWNER
	island_homes.clear()
	if save == null:
		return
	island_homes.assign(save.island_homes)
	_next_owner = OwnedState.migrate_saved_owners(save)
	_appearances.assign(save.owner_appearances)
	var found: Variant = save.player.get("discovered")
	_discovery.restore_found(found if found is Dictionary else {})


func place_starting_castle(peer_id: int) -> Variant:
	if peer_id > 1:
		_bind_progress_slot(peer_id)
		var previous := int(progress_for(peer_id).get("owner", 0))
		var owner := previous
		if owner < OwnedState.FIRST_DORMANT_OWNER:
			owner = (
				OwnedState.available_home_owner(
					_owners, _offline, int(has_local_host), island_homes.size()
				)
				if not island_homes.is_empty()
				else _reserve_owner()
			)
		if owner == 0:
			multiplayer.multiplayer_peer.disconnect_peer(peer_id)
			_forget_peer(peer_id)
			return null
		_owners[peer_id] = owner
		if previous == owner or not island_homes.is_empty():
			_rebind_owner(owner, peer_id)
		choose_initial_appearance(peer_id, _pending_appearances.get(peer_id, {}))
		_pending_appearances.erase(peer_id)
	if island_homes.is_empty():
		return StartCastle.place_for_peer(_world.get_node("worldMap"), peer_id)
	return null


func home_spawn(peer_id: int) -> Variant:
	if island_homes.is_empty():
		return null
	var slot: int = 0 if peer_id == 1 else _owners.get(peer_id, 0) - OwnedState.FIRST_DORMANT_OWNER
	return (
		island_homes[slot] + StartCastle.GATE_FRONT
		if slot >= 0 and slot < island_homes.size()
		else null
	)


func _reserve_owner() -> int:
	var owner := _next_owner
	_next_owner += 1
	return owner


func _rebind_owner(from: int, to: int) -> void:
	var moved_appearance := _appearances.has(from)
	if moved_appearance:
		_appearances[to] = _appearances[from]
		_appearances.erase(from)
	var changed := OwnedState.rebind_world(_world, from, to)
	_discovery.rebind_owner(from, to)
	if changed and not multiplayer.get_peers().is_empty():
		_receive_ownership.rpc(from, to)
	if moved_appearance:
		appearances_changed.emit()


@rpc("authority", "reliable", "call_remote")
func _receive_ownership(from: int, to: int) -> void:
	WallBuilder.rebind_world_owner(_world.get_node("worldMap"), from, to)


func _bind_progress_slot(peer_id: int) -> void:
	var identity := identity_for(peer_id)
	if identity.is_empty():
		return
	var username := name_for(peer_id).to_lower()
	var record: Variant = _offline.get(username)
	var claimed: bool = record is Dictionary and record.get("identity", "") != identity
	if username.is_empty() or claimed or username in _progress_slots.values():
		_progress_slots[peer_id] = identity
		return
	_progress_slots[peer_id] = username
	# A profile from an older save takes its existing progress into its first named slot.
	var legacy: Variant = _offline.get(identity)
	if record == null and legacy is Dictionary:
		legacy["identity"] = identity
		_offline[username] = legacy
		_offline.erase(identity)


func progress_for(peer_id: int) -> Dictionary:
	var slot := str(_progress_slots.get(peer_id, ""))
	var record: Variant = _offline.get(slot) if not slot.is_empty() else null
	return record if record is Dictionary else {}


func initial_position(peer_id: int, fallback: Vector2, host_progress: Dictionary) -> Vector2:
	var record := host_progress if peer_id == 1 else progress_for(peer_id)
	if peer_id != 1 and not record.is_empty():
		_inventory.set_peer_balance(peer_id, PlayerSave.balance_of(record))
	var map := _world.get_node("worldMap") as TileMap
	var saved: Variant = PlayerSave.position_of(record, map)
	if (
		saved is Vector2
		and WorldCellQueries.position_on_land(map, map.get_parent().to_global(saved))
	):
		return saved
	return fallback


func sync_to_peer(peer_id: int) -> void:
	var record := progress_for(peer_id)
	if record.is_empty():
		return
	var producers := _world.get_node("ProductionUpgrades") as ProductionUpgrades
	_inventory.record_peer_credit(peer_id, producers.take_stockpile(peer_id))
	_receive_inventory.rpc_id(peer_id, _inventory.peer_balance(peer_id))
	PlayerSave.apply_points(get_parent(), peer_id, record)
	var charted: Variant = record.get("charted")
	if charted is Dictionary and not charted.is_empty():
		var chart := ExploredMap.new()
		chart.replace_chunks(PlayerSave.decode_chart(charted))
		_peer_charts[peer_id] = chart
		_send_chart(peer_id, charted)


@rpc("authority", "reliable", "call_remote")
func _receive_inventory(balance: Vector2i) -> void:
	_inventory.restore_balance(balance)


func _send_chart(peer_id: int, charted: Dictionary) -> void:
	var part := {}
	for chunk in charted:
		part[chunk] = charted[chunk]
		if part.size() == CHART_CHUNKS_PER_MESSAGE:
			_receive_chart.rpc_id(peer_id, part, false)
			part.clear()
	_receive_chart.rpc_id(peer_id, part, true)


@rpc("authority", "reliable", "call_remote")
func _receive_chart(part: Dictionary, complete: bool) -> void:
	_joining_chart.merge(PlayerSave.decode_chart(part))
	if complete:
		_chart.restore_chart(_joining_chart, true)
		_joining_chart.clear()


func _send_chart_sample(cell: Vector2i) -> void:
	if not multiplayer.is_server() and multiplayer.get_peers().has(1):
		_record_chart_sample.rpc_id(1, cell)


@rpc("any_peer", "reliable", "call_remote")
func _record_chart_sample(cell: Vector2i) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not _progress_slots.has(peer_id):
		return
	var body := _world.get_node_or_null(str(peer_id)) as Node2D
	if body == null:
		return
	var map := _world.get_node("worldMap") as TileMap
	var observed := map.local_to_map(map.to_local(body.global_position))
	# Position and chart samples travel separately. The margin allows a
	# report to arrive before the latest replicated position.
	if Vector2(cell).distance_squared_to(Vector2(observed)) > CHART_POSITION_TOLERANCE ** 2:
		return
	var chart: ExploredMap = _peer_charts.get(peer_id)
	if chart == null:
		chart = ExploredMap.new()
		_peer_charts[peer_id] = chart
	chart.reveal(cell)


func capture_save(save: WorldSave) -> void:
	if not multiplayer.is_server():
		return
	save.host_display_name = name_for(1)
	save.owner_appearances.assign(_appearances)
	save.admin_profiles.assign(_admin_profiles)
	var progress := _offline.duplicate(true)
	for peer_id in _progress_slots:
		var body := _world.get_node_or_null(str(peer_id)) as Node2D
		if body != null and _owners.has(peer_id):
			progress[_progress_slots[peer_id]] = _capture_peer(peer_id, body)
	save.client_progress = progress
	save.island_homes.assign(island_homes)
	OwnedState.replace_saved_owners(save, _owners)


func remember_disconnect(peer_id: int, body: Node2D) -> void:
	var slot := str(_progress_slots.get(peer_id, ""))
	var had_appearance := _appearances.has(peer_id)
	if _owners.has(peer_id):
		if body != null and not slot.is_empty():
			_offline[slot] = _capture_peer(peer_id, body)
		_rebind_owner(peer_id, _owners[peer_id])
	_inventory.forget_peer_balance(peer_id)
	var had_role_or_name := is_admin(peer_id) or _names.has(peer_id)
	_forget_peer(peer_id)
	if (had_role_or_name or had_appearance) and not multiplayer.get_peers().is_empty():
		publish_roster(true)


func _forget_peer(peer_id: int) -> void:
	_challenges.erase(peer_id)
	_pending_appearances.erase(peer_id)
	_names.erase(peer_id)
	_progress_slots.erase(peer_id)
	_identities.erase(peer_id)
	_owners.erase(peer_id)
	_peer_charts.erase(peer_id)


func _capture_peer(peer_id: int, body: Node2D) -> Dictionary:
	var balance := _inventory.peer_balance(peer_id)
	var record := {
		"identity": identity_for(peer_id),
		"wood": balance.x,
		"stone": balance.y,
		"charted": PlayerSave.encode_chart(_peer_charts.get(peer_id)),
		"owner": _owners[peer_id]
	}
	record.merge(PlayerSave.capture_position_and_gear(body))
	return record.merged(PlayerSave.capture_points(get_parent(), peer_id))
