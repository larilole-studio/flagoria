extends Node

signal names_changed
signal appearances_changed
signal join_rejected(message: String)

enum JoinPart { ALL, SUMMARY, CHART }

const JoinHandshake = preload("res://Scripts/net/join_handshake.gd")
const PeerSend := preload("res://Scripts/net/peer_send.gd")
const JoinAppearance = preload("res://Scripts/net/join_appearance.gd")
const OwnedState = preload("res://Scripts/net/owned_state.gd")
const PlayerInvites = preload("res://Scripts/net/player_invites.gd")
const SessionAuth = preload("res://Scripts/net/session_auth.gd")
const CHART_CHUNKS_PER_MESSAGE := 128
const CHART_POSITION_TOLERANCE := 64

var key_path_override := ""
var kingdom_owner := func(peer_id: int) -> int: return _owners.get(peer_id, peer_id)
var local_chart := ExploredMap.new()
var island_homes: Array[Vector2i] = []
var has_local_host := true
var presence := preload("res://Scripts/net/player_presence.gd").new()
var _auth := SessionAuth.new()
var _invites := PlayerInvites.new(_auth)
var _identities: Dictionary[int, String] = {}
var _offline := {}
var _progress_slots: Dictionary[int, String] = {}
var _names: Dictionary[int, String] = {}
var _appearances: Dictionary[int, Dictionary] = {}
var _admin_profiles: Array[String] = []
var _admin_peers := PackedInt32Array()
var _pending_appearances: Dictionary[int, Dictionary] = {}
var _owners: Dictionary[int, int] = {}
var _peer_charts: Dictionary[int, ExploredMap] = {}
var _joining_chart := {}
var _outgoing_charts: Dictionary[int, Array] = {}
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
	_invites.install(self, _names, _owners, _offline, _admin_profiles)


func restore_local_chart(chunks: Dictionary) -> void:
	_chart.restore_chart(chunks)


func configure_host(password := "", reserve_seconds := -1) -> void:
	_reserve_seconds = reserve_seconds
	_auth.configure_host(
		multiplayer as SceneMultiplayer, _admit_peer, _forget_peer, password, reserve_seconds >= 0
	)
	set_process(_reserve_seconds >= 0)


func configure_client(
	host: String,
	port: int,
	username := "",
	appearance := {},
	read_password := Callable(),
	invite_code := ""
) -> void:
	_auth.configure_client(
		multiplayer as SceneMultiplayer,
		host,
		port,
		username,
		appearance,
		key_path_override,
		read_password,
		invite_code
	)


func _exit_tree() -> void:
	_auth.detach()


func _process(_delta: float) -> void:
	_auth.service()
	_expire_seats()
	_service_charts()


func _admit_peer(
	peer_id: int, username: String, identity: String, choice: Dictionary, invite: Dictionary
) -> int:
	var dedicated_home := _reserve_seconds >= 0 and not island_homes.is_empty()
	if dedicated_home:
		_expire_seats()
	var previous_peer: Variant = _identities.find_key(identity)
	var replacing_peer := 0
	if dedicated_home and previous_peer != null and _owners.has(previous_peer):
		var previous_name := name_for(previous_peer)
		if previous_name.is_empty() or previous_name.nocasecmp_to(username) == 0:
			replacing_peer = previous_peer
	var rejection := _invites.authorize(
		peer_id, username, identity, previous_peer != null, invite, replacing_peer
	)
	if rejection != 0:
		return rejection
	if replacing_peer != 0:
		_auth.disconnect_for_rejoin(replacing_peer)
		get_parent().remove_player(replacing_peer, true)
	if not username.is_empty():
		_names[peer_id] = username
	# A second copy of an active profile joins as a fresh guest.
	if not identity.is_empty() and (previous_peer == null or replacing_peer != 0):
		_identities[peer_id] = identity
	if dedicated_home:
		_bind_progress_slot(peer_id)
		var progress := progress_for(peer_id)
		var owner := OwnedState.claimable_home(
			_owners.values() + _claimed_seats.values(),
			_seat_profiles,
			_progress_slots.get(peer_id, ""),
			int(progress.get("home_seat", progress.get("owner", 0))),
			int(has_local_host),
			island_homes.size()
		)
		if owner == 0:
			return JoinHandshake.NO_HOME
		_claimed_seats[peer_id] = owner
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
		return _identity_for(peer_id) in _admin_profiles
	return peer_id in _admin_peers


func set_admin(peer_id: int, enabled: bool) -> bool:
	if not _invites.set_admin(_identity_for(peer_id), enabled):
		return false
	publish_roster()
	return true


func publish_roster() -> void:
	presence.update_online(_owners.keys(), has_local_host)
	var peers := multiplayer.get_peers()
	if not peers.is_empty():
		_receive_roster.rpc(_names, presence.encode(_appearances, peers, is_admin))
	names_changed.emit()


@rpc("authority", "reliable", "call_remote")
func _receive_roster(names: Dictionary, roster: Dictionary) -> void:
	presence.decode(roster)
	_names.assign(names)
	_admin_peers = roster["admins"]
	if _appearances != roster["appearances"]:
		_appearances.assign(roster["appearances"])
		appearances_changed.emit()
	names_changed.emit()


func _identity_for(peer_id: int) -> String:
	return _identities.get(peer_id, "")


func load_progress(save: WorldSave) -> void:
	_offline.assign(save.client_progress.duplicate(true) if save != null else {})
	_invites.load_state(save)
	_admin_profiles.clear()
	if save != null:
		_admin_profiles.assign(save.admin_profiles)
	_appearances.clear()
	_owners.clear()
	_claimed_seats.clear()
	_seat_profiles.clear()
	_peer_charts.clear()
	_joining_chart.clear()
	_outgoing_charts.clear()
	_progress_slots.clear()
	_next_owner = OwnedState.FIRST_DORMANT_OWNER
	island_homes.clear()
	if save == null:
		return
	island_homes.assign(save.island_homes)
	_next_owner = OwnedState.migrate_saved_owners(save)
	if _reserve_seconds >= 0:
		var deadline := OwnedState.seat_deadline(_reserve_seconds)
		var first_slot := int(has_local_host)
		_seat_profiles.assign(
			OwnedState.restore_reservations(_offline, first_slot, island_homes.size(), deadline)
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
		var owner: int = _claimed_seats.get(peer_id, 0) if dedicated_home else previous
		if dedicated_home:
			_claimed_seats.erase(peer_id)
		elif owner < OwnedState.FIRST_DORMANT_OWNER:
			owner = (
				OwnedState.available_home_owner(
					_owners, _offline, int(has_local_host), island_homes.size()
				)
				if not island_homes.is_empty()
				else _reserve_owner()
			)
		if owner == 0 or not _invites.can_spawn(peer_id, name_for(peer_id), _identity_for(peer_id)):
			_auth.reject_spawn(peer_id, owner == 0)
			_forget_peer(peer_id)
			return null
		presence.clear_departure(_progress_slots.get(peer_id, peer_id))
		_owners[peer_id] = owner
		if dedicated_home:
			_seat_profiles.erase(owner)
			if previous >= OwnedState.FIRST_DORMANT_OWNER and not _is_home_owner(previous):
				_rebind_owner(previous, peer_id)
		_invites.finish_admission(peer_id, name_for(peer_id), _identity_for(peer_id))
		if previous == owner or not island_homes.is_empty():
			_rebind_owner(owner, peer_id)
		choose_initial_appearance(peer_id, _pending_appearances.get(peer_id, {}))
		_pending_appearances.erase(peer_id)
		_auth.handshake.admitted(peer_id, owner)
	if island_homes.is_empty():
		return StartCastle.place_for_peer(_world.get_node("worldMap"), peer_id)
	return null


func _is_home_owner(owner: int) -> bool:
	var index := owner - OwnedState.FIRST_DORMANT_OWNER
	return index >= int(has_local_host) and index < island_homes.size()


func _expire_seats() -> void:
	var released := OwnedState.expired_reservations(_seat_profiles, _claimed_seats, _offline)
	for owner in released:
		var record: Dictionary = _offline[_seat_profiles[owner]]
		_release_seat(owner, owner, record)
		_seat_profiles.erase(owner)
	if not released.is_empty():
		publish_roster()


func _release_seat(owner: int, from: int, record: Dictionary) -> void:
	var archive := _reserve_owner()
	var anchor := island_homes[owner - OwnedState.FIRST_DORMANT_OWNER]
	_rebind_owner(from, archive)
	_release_home(anchor, archive, owner)
	if not multiplayer.get_peers().is_empty():
		_release_home.rpc(anchor, archive, owner)
	if not record.is_empty():
		record["home_seat"] = owner
		record["owner"] = archive
		record.erase("seat_until")


@rpc("authority", "reliable", "call_remote")
func _release_home(anchor: Vector2i, archive: int, owner: int) -> void:
	StartCastle.release_planned(_world.get_node("worldMap"), anchor, archive, owner)


func can_spawn_player(peer_id: int) -> bool:
	return peer_id == 1 or _owners.has(peer_id)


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
	var identity := _identity_for(peer_id)
	if not identity.is_empty():
		# A profile from an older save takes its existing progress into its first named slot.
		_progress_slots[peer_id] = _invites.progress_slot(
			peer_id, name_for(peer_id), identity, _seat_profiles, _progress_slots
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


func sync_to_peer(peer_id: int, part := JoinPart.ALL) -> void:
	var record := progress_for(peer_id)
	if record.is_empty():
		return
	var charted: Variant = record.get("charted")
	if part != JoinPart.CHART:
		_sync_progress(peer_id, record)
		if charted is Dictionary and not charted.is_empty():
			var chart: ExploredMap = _peer_charts.get(peer_id, ExploredMap.new())
			chart.merge_chunks(PlayerSave.decode_chart(charted))
			_peer_charts[peer_id] = chart
	if part != JoinPart.SUMMARY and charted is Dictionary and not charted.is_empty():
		_send_chart(peer_id, charted)


func _sync_progress(peer_id: int, record: Dictionary) -> void:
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


@rpc("authority", "reliable", "call_remote")
func _receive_away_summary(report: Dictionary) -> void:
	var panel := AwaySummaryPopup.new()
	get_node("../CanvasLayer1").add_child(panel)
	panel.show_report(report)


@rpc("authority", "reliable", "call_remote")
func _receive_inventory(balance: Vector2i) -> void:
	_inventory.restore_balance(balance)


func _send_chart(peer_id: int, charted: Dictionary) -> void:
	var parts: Array[Dictionary] = []
	var part := {}
	for chunk in charted:
		part[chunk] = charted[chunk]
		if part.size() == CHART_CHUNKS_PER_MESSAGE:
			parts.append(part)
			part = {}
	parts.append(part)
	if PeerSend.websocket(multiplayer.multiplayer_peer) != null:
		_outgoing_charts[peer_id] = parts
	else:
		for i in parts.size():
			_receive_chart.rpc_id(peer_id, parts[i], i == parts.size() - 1)


func _service_charts() -> void:
	if _outgoing_charts.is_empty():
		return
	var transport := PeerSend.websocket(multiplayer.multiplayer_peer)
	if transport == null:
		_outgoing_charts.clear()
		return
	for peer_id: int in _outgoing_charts.keys():
		if not PeerSend.is_open(multiplayer, peer_id):
			_outgoing_charts.erase(peer_id)
			continue
		var socket := transport.get_peer(peer_id)
		var parts: Array = _outgoing_charts[peer_id]
		var complete := parts.size() == 1
		var size := var_to_bytes(parts[0]).size() + 256
		if (
			socket.get_current_outbound_buffered_amount() + size + 16 * 1024
			> socket.outbound_buffer_size
		):
			continue
		if rpc_id(peer_id, &"_receive_chart", parts[0], complete) == OK:
			parts.pop_front()
			if complete:
				_outgoing_charts.erase(peer_id)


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
	_invites.capture_state(save)
	var progress := _offline.duplicate(true)
	for peer_id in _progress_slots:
		var body := _world.get_node_or_null(str(peer_id)) as Node2D
		if body != null and _owners.has(peer_id):
			progress[_progress_slots[peer_id]] = _capture_peer(peer_id, body)
	save.client_progress = progress
	save.island_homes.assign(island_homes)
	OwnedState.replace_saved_owners(save, _owners)


func remember_disconnect(peer_id: int, body: Node2D, rejoining := false) -> void:
	var slot := str(_progress_slots.get(peer_id, ""))
	var was_playing := _owners.has(peer_id)
	if was_playing:
		presence.remember_departure(self, peer_id, _progress_slots.get(peer_id, peer_id))
		var owner := _owners[peer_id]
		if body != null and not slot.is_empty():
			_offline[slot] = _capture_peer(peer_id, body)
		var record := progress_for(peer_id)
		var dedicated_home := _reserve_seconds >= 0 and _is_home_owner(owner)
		if dedicated_home and (record.is_empty() or (_reserve_seconds == 0 and not rejoining)):
			_release_seat(owner, peer_id, record)
		else:
			_rebind_owner(peer_id, owner)
			if dedicated_home:
				record["owner"] = owner
				record["seat_until"] = OwnedState.seat_deadline(_reserve_seconds)
				_seat_profiles[owner] = slot
	_inventory.forget_peer_balance(peer_id)
	var had_role_or_name := is_admin(peer_id) or _names.has(peer_id)
	_forget_peer(peer_id)
	if was_playing or had_role_or_name:
		publish_roster()


func _forget_peer(peer_id: int) -> void:
	_invites.forget(peer_id)
	_pending_appearances.erase(peer_id)
	_claimed_seats.erase(peer_id)
	_names.erase(peer_id)
	_progress_slots.erase(peer_id)
	_identities.erase(peer_id)
	_owners.erase(peer_id)
	_peer_charts.erase(peer_id)
	_outgoing_charts.erase(peer_id)


func _capture_peer(peer_id: int, body: Node2D) -> Dictionary:
	var record := PlayerSave.capture_peer(get_parent(), peer_id, body, _peer_charts.get(peer_id))
	record["identity"] = _identity_for(peer_id)
	record["owner"] = _owners[peer_id]
	if _reserve_seconds >= 0 and _is_home_owner(_owners[peer_id]):
		record["seat_until"] = OwnedState.seat_deadline(_reserve_seconds)
	return record
