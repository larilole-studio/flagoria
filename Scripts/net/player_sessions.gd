extends Node

signal names_changed
signal appearances_changed

const DeviceKey = preload("res://Scripts/net/device_key.gd")
const DeviceJoin = preload("res://Scripts/net/device_join.gd")
const JoinAppearance = preload("res://Scripts/net/join_appearance.gd")
const OwnedState = preload("res://Scripts/net/owned_state.gd")
const PlayerInvites = preload("res://Scripts/net/player_invites.gd")
const CHART_CHUNKS_PER_MESSAGE := 128
const CHART_POSITION_TOLERANCE := 64

var key_path_override := ""
var local_chart := ExploredMap.new()
var island_homes: Array[Vector2i] = []
var has_local_host := true
var require_invite := false
var _device_join := DeviceJoin.new()
var _invites := PlayerInvites.new(_device_join, _invitable_username, _invite_player_rows)
var _identities: Dictionary[int, String] = {}
var _username_bindings: Dictionary[String, String] = {}
var _offline := {}
var _progress_slots: Dictionary[int, String] = {}
var _names: Dictionary[int, String] = {}
var _appearances: Dictionary[int, Dictionary] = {}
var _admin_profiles: Array[String] = []
var _admin_peers := PackedInt32Array()
var _pending_appearances: Dictionary[int, Dictionary] = {}
var _pending_invites: Dictionary[int, Dictionary] = {}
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
	_invites.name = "PlayerInvites"
	add_child(_invites)
	names_changed.connect(_invites.publish_rows)
	if DisplayServer.get_name() != "headless" and "--server" not in OS.get_cmdline_user_args():
		DeviceKey.prepare.call_deferred()


func restore_local_chart(chunks: Dictionary) -> void:
	_chart.restore_chart(chunks)


func configure_host() -> void:
	if has_local_host:
		require_invite = OS.get_environment("FLAGORIA_SERVER_REQUIRE_INVITE") == "1"
	_device_join.configure_host(multiplayer as SceneMultiplayer, _accept_join, _forget_peer)


func configure_client(
	host: String, port: int, username := "", appearance := {}, invite_code := ""
) -> void:
	var endpoint := host if "://" in host else host.to_lower()
	var key := DeviceKey.load_or_create(endpoint, port, key_path_override)
	_device_join.configure_client(
		multiplayer as SceneMultiplayer, key, username, appearance, invite_code
	)


func _exit_tree() -> void:
	_device_join.detach()


func _accept_join(peer_id: int, join: Dictionary) -> bool:
	var username: String = join["username"]
	var normalized := username.to_lower()
	var identity: String = join["identity"]
	var invite: Dictionary = join["invite"]
	var active_profile := not identity.is_empty() and identity in _identities.values()
	if (
		not username.is_empty()
		and (identity.is_empty() or active_profile or _name_in_use(normalized))
	):
		return false
	if not _authorize_name(normalized, identity, invite):
		return false
	if not username.is_empty():
		_names[peer_id] = username
	# A second copy of an active profile joins as a fresh guest.
	if not identity.is_empty() and not active_profile:
		_identities[peer_id] = identity
	_pending_appearances[peer_id] = join["choice"]
	if not invite.is_empty():
		_pending_invites[peer_id] = invite
	return true


func _name_in_use(username: String) -> bool:
	for peer_id in _names:
		if (peer_id != 1 or has_local_host) and name_for(peer_id).to_lower() == username:
			return true
	return false


func _authorize_name(username: String, identity: String, invite: Dictionary) -> bool:
	if username.is_empty():
		return not require_invite
	if not invite.is_empty():
		return _invites.matches(username, invite["proof"], invite["context"])
	if _username_bindings.has(username) or _offline.get(username) is Dictionary:
		return _username_bindings.get(username) == identity
	var legacy_admin := identity in _admin_profiles and identity not in _username_bindings.values()
	return not require_invite or legacy_admin or _can_bootstrap(username, identity)


func _can_bootstrap(username: String, identity: String) -> bool:
	if (
		has_local_host
		or username.is_empty()
		or identity.is_empty()
		or not _admin_profiles.is_empty()
	):
		return false
	var legacy_slot := _offline.is_empty() or _offline.get(identity) is Dictionary
	return (
		_username_bindings.get(username) == identity
		or (_username_bindings.is_empty() and legacy_slot)
	)


func set_host_name(value: String) -> void:
	var host_name := DeviceJoin.clean_name(value)
	if host_name.is_empty():
		_names.erase(1)
	else:
		_names[1] = host_name


func name_for(peer_id: int) -> String:
	return _names.get(peer_id, "")


func _invitable_username(raw_name: String) -> String:
	var username := DeviceJoin.clean_name(raw_name).to_lower()
	return "" if has_local_host and username == name_for(1).to_lower() else username


func _invite_player_rows() -> Dictionary:
	var rows := {}
	for username in _username_bindings:
		rows[username] = {"username": username, "online": false, "bound": true}
	for peer_id in _names:
		if _owners.has(peer_id):
			var display_name := name_for(peer_id)
			var username := display_name.to_lower()
			rows[username] = {"username": display_name, "online": true, "bound": true}
	return rows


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
	if not multiplayer.is_server():
		return false
	var profile := _identity_for(peer_id)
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


func _identity_for(peer_id: int) -> String:
	return _identities.get(peer_id, "")


func load_progress(save: WorldSave) -> void:
	_offline = save.client_progress.duplicate(true) if save != null else {}
	_username_bindings.clear()
	_admin_profiles.clear()
	_invites.load_entries(save.player_invites if save != null else {})
	if save != null:
		_username_bindings.assign(save.known_username_bindings())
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
		var identity := _identity_for(peer_id)
		var username := name_for(peer_id).to_lower()
		var invite: Dictionary = _pending_invites.get(peer_id, {})
		if not _authorize_name(username, identity, invite):
			multiplayer.multiplayer_peer.disconnect_peer(peer_id)
			_forget_peer(peer_id)
			return null
		var bootstrap_admin := _can_bootstrap(username, identity)
		if not identity.is_empty():
			_progress_slots[peer_id] = identity if username.is_empty() else username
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
		if not username.is_empty():
			_bind_username(username, identity)
			if not invite.is_empty():
				_invites.revoke(username)
		if bootstrap_admin:
			_admin_profiles.append(identity)
		_pending_invites.erase(peer_id)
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


func has_admitted_player(peer_id: int) -> bool:
	return peer_id == 1 or _owners.has(peer_id)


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


func _bind_username(username: String, identity: String) -> void:
	var previous: String = _username_bindings.get(username, "")
	if previous != identity and previous in _admin_profiles:
		_admin_profiles.erase(previous)
		if identity not in _admin_profiles:
			_admin_profiles.append(identity)
	_username_bindings[username] = identity
	# A profile from an older save takes its existing progress into its first named slot.
	var record: Variant = _offline.get(username)
	if record is Dictionary:
		record["identity"] = identity
		return
	var legacy: Variant = _offline.get(identity)
	if legacy is Dictionary:
		legacy["identity"] = identity
		_offline[username] = legacy
		_offline.erase(identity)


func progress_for(peer_id: int) -> Dictionary:
	var slot := str(_progress_slots.get(peer_id, ""))
	if slot.is_empty():
		return {}
	var record: Variant = _offline.get(slot, _offline.get(_identity_for(peer_id)))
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
	save.username_bindings.assign(_username_bindings)
	save.player_invites = _invites.save_entries()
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
	_device_join.forget(peer_id)
	_pending_appearances.erase(peer_id)
	_pending_invites.erase(peer_id)
	_names.erase(peer_id)
	_progress_slots.erase(peer_id)
	_identities.erase(peer_id)
	_owners.erase(peer_id)
	_peer_charts.erase(peer_id)


func _capture_peer(peer_id: int, body: Node2D) -> Dictionary:
	var balance := _inventory.peer_balance(peer_id)
	var record := {
		"identity": _identity_for(peer_id),
		"wood": balance.x,
		"stone": balance.y,
		"charted": PlayerSave.encode_chart(_peer_charts.get(peer_id)),
		"owner": _owners[peer_id]
	}
	record.merge(PlayerSave.capture_position_and_gear(body))
	return record.merged(PlayerSave.capture_points(get_parent(), peer_id))
