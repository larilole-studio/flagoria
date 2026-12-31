extends Node

signal names_changed
signal appearances_changed
signal join_rejected(message: String)

const JoinHandshake = preload("res://Scripts/net/join_handshake.gd")
const JoinAppearance = preload("res://Scripts/net/join_appearance.gd")
const OwnedState = preload("res://Scripts/net/owned_state.gd")
const SessionAuth = preload("res://Scripts/net/session_auth.gd")
const MAX_RECENT_PLAYERS := 24
const CHART_CHUNKS_PER_MESSAGE := 128
const CHART_POSITION_TOLERANCE := 64

var key_path_override := ""
var kingdom_owner := func(peer_id: int) -> int: return _owners.get(peer_id, peer_id)
var local_chart := ExploredMap.new()
var island_homes: Array[Vector2i] = []
var has_local_host := true
var online_players := PackedInt32Array()
var offline_players: Array[Dictionary] = []
var _auth := SessionAuth.new()
var _identities: Dictionary[int, String] = {}
var _offline := {}
var _progress_slots: Dictionary[int, String] = {}
var _names: Dictionary[int, String] = {}
var _appearances: Dictionary[int, Dictionary] = {}
var _last_seen := {}
var _admin_profiles: Array[String] = []
var _admin_peers := PackedInt32Array()
var _pending_appearances: Dictionary[int, Dictionary] = {}
var _owners: Dictionary[int, int] = {}
var _peer_charts: Dictionary[int, ExploredMap] = {}
var _joining_chart := {}
var _next_owner := OwnedState.FIRST_DORMANT_OWNER
var _reserve_seconds := -1
var _seat_profiles: Dictionary[int, String] = {}
var _claimed_seats: Dictionary[int, int] = {}
@onready var _inventory: Inventory = $"../Inventory"
@onready var _world: Node = $"../World"
@onready var _chart: MapChart = $"../CanvasLayer1/MapChart"
@onready var _discovery: DiscoveryPoints = $"../Discovery"


func _ready() -> void:
	var recorded: Signal = _world.get_node("BuildingHealth").building_damage_recorded
	recorded.connect(AwaySummary.record_offline_damage.bind(_offline))
	_auth.handshake.join_rejected.connect(join_rejected.emit)
	set_process(false)
	_chart.explored = local_chart
	_chart.cells_revealed.connect(_send_chart_sample)
	_auth.prepare_local_key()


func restore_local_chart(chunks: Dictionary) -> void:
	_chart.restore_chart(chunks)


func configure_host(password := "", reserve_seconds := -1) -> void:
	_reserve_seconds = reserve_seconds
	_auth.configure_host(
		multiplayer as SceneMultiplayer, _admit_peer, _forget_peer, password, reserve_seconds >= 0
	)
	set_process(_reserve_seconds >= 0)


func configure_client(
	host: String, port: int, username := "", appearance := {}, read_password := Callable()
) -> void:
	_auth.configure_client(
		multiplayer as SceneMultiplayer,
		host,
		port,
		username,
		appearance,
		key_path_override,
		read_password
	)


func _exit_tree() -> void:
	_auth.detach()


func _process(_delta: float) -> void:
	_auth.service()
	_expire_seats()


func _admit_peer(peer_id: int, username: String, identity: String, choice: Dictionary) -> int:
	var dedicated_home := _reserve_seconds >= 0 and not island_homes.is_empty()
	if dedicated_home:
		_expire_seats()
	var active_profile := not identity.is_empty() and identity in _identities.values()
	if not username.is_empty():
		if not _auth.can_use_name(username.to_lower(), identity, active_profile, _names, _offline):
			return JoinHandshake.NAME_REJECTED
		_names[peer_id] = username
	# A second copy of an active profile joins as a fresh guest.
	if not identity.is_empty() and not active_profile:
		_identities[peer_id] = identity
	if dedicated_home:
		_bind_progress_slot(peer_id)
		if not _claim_seat(peer_id):
			return JoinHandshake.NO_HOME
	_pending_appearances[peer_id] = choice
	return 0


func set_host_name(value: String) -> void:
	var host_name := SessionAuth.clean_name(value)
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
	online_players = PackedInt32Array(_owners.keys())
	if has_local_host:
		online_players.append(1)
	offline_players.assign(_last_seen.values())
	if online_players.is_empty() and offline_players.is_empty() and not force:
		return
	var admins := PackedInt32Array()
	for peer_id in multiplayer.get_peers():
		if is_admin(peer_id):
			admins.append(peer_id)
	if not multiplayer.get_peers().is_empty():
		_receive_roster.rpc(_names, admins, _appearances, online_players, offline_players)
	names_changed.emit()


@rpc("authority", "reliable", "call_remote")
func _receive_roster(
	names: Dictionary,
	admins: PackedInt32Array,
	appearances: Dictionary,
	online: PackedInt32Array,
	offline: Array
) -> void:
	online_players = online
	offline_players.assign(offline)
	_names.assign(names)
	_admin_peers = admins
	if _appearances != appearances:
		_appearances.assign(appearances)
		appearances_changed.emit()
	names_changed.emit()


func identity_for(peer_id: int) -> String:
	return _identities.get(peer_id, "")


func load_progress(save: WorldSave) -> void:
	_offline.assign(save.client_progress.duplicate(true) if save != null else {})
	_auth.username_bindings.assign(save.username_bindings if save != null else {})
	_admin_profiles.clear()
	if save != null:
		_admin_profiles.assign(save.admin_profiles)
	_appearances.clear()
	_owners.clear()
	_claimed_seats.clear()
	_seat_profiles.clear()
	_peer_charts.clear()
	_joining_chart.clear()
	_progress_slots.clear()
	_next_owner = OwnedState.FIRST_DORMANT_OWNER
	island_homes.clear()
	if save == null:
		return
	island_homes.assign(save.island_homes)
	_next_owner = OwnedState.migrate_saved_owners(save)
	if _reserve_seconds >= 0:
		_seat_profiles.assign(
			OwnedState.restore_reservations(
				_offline, int(has_local_host), island_homes.size(), _seat_deadline()
			)
		)
	_appearances.assign(save.owner_appearances)
	var found: Variant = save.player.get("discovered")
	_discovery.restore_found(found if found is Dictionary else {})


func place_starting_castle(peer_id: int) -> Variant:
	if peer_id > 1:
		var dedicated_home := _reserve_seconds >= 0 and not island_homes.is_empty()
		if not dedicated_home:
			_bind_progress_slot(peer_id)
		var previous := int(progress_for(peer_id).get("owner", 0))
		var owner := previous
		if dedicated_home:
			owner = _claimed_seats.get(peer_id, 0)
			_claimed_seats.erase(peer_id)
		elif owner < OwnedState.FIRST_DORMANT_OWNER:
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
		_last_seen.erase(_presence_key(peer_id))
		_owners[peer_id] = owner
		if dedicated_home:
			_seat_profiles.erase(owner)
			if previous >= OwnedState.FIRST_DORMANT_OWNER and not _is_home_owner(previous):
				_rebind_owner(previous, peer_id)
		var username := name_for(peer_id).to_lower()
		if not username.is_empty():
			_auth.username_bindings[username] = identity_for(peer_id)
		if previous == owner or not island_homes.is_empty():
			_rebind_owner(owner, peer_id)
		choose_initial_appearance(peer_id, _pending_appearances.get(peer_id, {}))
		_pending_appearances.erase(peer_id)
	if island_homes.is_empty():
		return StartCastle.place_for_peer(_world.get_node("worldMap"), peer_id)
	return null


func _is_home_owner(owner: int) -> bool:
	var index := owner - OwnedState.FIRST_DORMANT_OWNER
	return index >= int(has_local_host) and index < island_homes.size()


func _claim_seat(peer_id: int) -> bool:
	var owner := OwnedState.claimable_home(
		_owners.values() + _claimed_seats.values(),
		_seat_profiles,
		_progress_slots.get(peer_id, ""),
		int(progress_for(peer_id).get("owner", 0)),
		int(has_local_host),
		island_homes.size()
	)
	if owner == 0:
		return false
	_claimed_seats[peer_id] = owner
	return true


func _seat_deadline() -> float:
	return Time.get_unix_time_from_system() + _reserve_seconds


func _expire_seats() -> void:
	if _seat_profiles.is_empty():
		return
	var now := Time.get_unix_time_from_system()
	var claimed := _claimed_seats.values()
	var released := false
	for owner: int in _seat_profiles.keys():
		if owner in claimed:
			continue
		var record: Dictionary = _offline[_seat_profiles[owner]]
		if now >= float(record["seat_until"]):
			record["owner"] = _release_seat(owner, owner)
			record.erase("seat_until")
			_seat_profiles.erase(owner)
			released = true
	if released:
		publish_roster(true)


func _release_seat(owner: int, from: int) -> int:
	var archive := _reserve_owner()
	var anchor := island_homes[owner - OwnedState.FIRST_DORMANT_OWNER]
	_rebind_owner(from, archive)
	_release_home(anchor, archive, owner)
	if not multiplayer.get_peers().is_empty():
		_release_home.rpc(anchor, archive, owner)
	return archive


@rpc("authority", "reliable", "call_remote")
func _release_home(anchor: Vector2i, archive: int, owner: int) -> void:
	StartCastle.release_planned(_world.get_node("worldMap"), anchor, archive, owner)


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
	var owner := maxi(_next_owner, OwnedState.FIRST_DORMANT_OWNER + island_homes.size())
	_next_owner = owner + 1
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
	if not identity.is_empty():
		# A profile from an older save takes its existing progress into its first named slot.
		_progress_slots[peer_id] = OwnedState.progress_slot(
			_offline, _seat_profiles, _progress_slots, identity, name_for(peer_id)
		)


func progress_for(peer_id: int) -> Dictionary:
	var record: Variant = _offline.get(_progress_slots.get(peer_id, ""))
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
	var collected := producers.take_stockpile(peer_id)
	_inventory.record_peer_credit(peer_id, collected)
	_receive_inventory.rpc_id(peer_id, _inventory.peer_balance(peer_id))
	if record.has("away"):
		var report := AwaySummary.report_of(
			record, AwaySummary.holdings_of(_world, peer_id), collected
		)
		_receive_away_summary.rpc_id(peer_id, report)
	PlayerSave.apply_points(get_parent(), peer_id, record)
	var charted: Variant = record.get("charted")
	if charted is Dictionary and not charted.is_empty():
		var chart := ExploredMap.new()
		chart.replace_chunks(PlayerSave.decode_chart(charted))
		_peer_charts[peer_id] = chart
		_send_chart(peer_id, charted)


@rpc("authority", "reliable", "call_remote")
func _receive_away_summary(report: Dictionary) -> void:
	var panel := AwaySummaryPopup.new()
	get_node("../CanvasLayer1").add_child(panel)
	panel.show_report(report)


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
		_chart.restore_rejoin_chart(_joining_chart)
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
	save.username_bindings.assign(_auth.username_bindings)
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
	var was_playing := _owners.has(peer_id)
	if was_playing:
		_record_last_seen(peer_id)
		var owner := _owners[peer_id]
		if body != null and not slot.is_empty():
			_offline[slot] = _capture_peer(peer_id, body)
		var record := progress_for(peer_id)
		var dedicated_home := _reserve_seconds >= 0 and _is_home_owner(owner)
		if dedicated_home and (_reserve_seconds == 0 or record.is_empty()):
			var archive := _release_seat(owner, peer_id)
			if not record.is_empty():
				record["owner"] = archive
				record.erase("seat_until")
		else:
			_rebind_owner(peer_id, owner)
			if dedicated_home:
				record["owner"] = owner
				record["seat_until"] = _seat_deadline()
				_seat_profiles[owner] = slot
	_inventory.forget_peer_balance(peer_id)
	var had_role_or_name := is_admin(peer_id) or _names.has(peer_id)
	_forget_peer(peer_id)
	if was_playing or had_role_or_name:
		publish_roster(true)


func _presence_key(peer_id: int) -> Variant:
	return _progress_slots.get(peer_id, peer_id)


func _record_last_seen(peer_id: int) -> void:
	var points := get_parent().get_node("Points") as Points
	var key: Variant = _presence_key(peer_id)
	_last_seen.erase(key)
	_last_seen[key] = {
		"name": name_for(peer_id),
		"appearance": appearance_for(peer_id),
		"score": points.total_of(peer_id),
		"last_seen": int(Time.get_unix_time_from_system())
	}
	if _last_seen.size() > MAX_RECENT_PLAYERS:
		_last_seen.erase(_last_seen.keys()[0])


func _forget_peer(peer_id: int) -> void:
	_pending_appearances.erase(peer_id)
	_claimed_seats.erase(peer_id)
	_names.erase(peer_id)
	_progress_slots.erase(peer_id)
	_identities.erase(peer_id)
	_owners.erase(peer_id)
	_peer_charts.erase(peer_id)


func _capture_peer(peer_id: int, body: Node2D) -> Dictionary:
	var record := PlayerSave.capture_peer(get_parent(), peer_id, body, _peer_charts.get(peer_id))
	record["identity"] = identity_for(peer_id)
	record["owner"] = _owners[peer_id]
	if _reserve_seconds >= 0 and _is_home_owner(_owners[peer_id]):
		record["seat_until"] = _seat_deadline()
	return record
