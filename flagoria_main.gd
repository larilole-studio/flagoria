extends Node2D

const DedicatedServer = preload("res://Scripts/net/dedicated_server.gd")
const JoinAddress = preload("res://Scripts/net/join_address.gd")
const PeerSend = preload("res://Scripts/net/peer_send.gd")
const JoinDial = preload("res://Scripts/net/join_dial.gd")
const MapJoinSync = preload("res://Scripts/net/map_join_sync.gd")
const WorldOpening = preload("res://Scripts/world/world_opening.gd")
const PORT = 9786
const REJOIN_HANDOFF := &"server_rejoin"
const JOIN_CUTS_PER_MESSAGE := MapJoinSync.UDP_CUT_ROWS
var session_peer = ENetMultiplayerPeer.new()
const Player = preload("res://Scripts/player/character_body_2d.tscn")
var _dedicated_server := DedicatedServer.new()
var _map_join := MapJoinSync.new()
@onready var address_entry: LineEdit = %AddressEntry
var world_params: MapGenParams
## The world save this match writes.
var save_name := ""
## Client: the spot the server picked for its own player, until it is placed.
var _own_spot := Vector2.INF
## Server spots for players not yet spawned here (#352). Applied in
## _apply_player_spots / _on_world_child_entered so a late joiner never draws
## another player at (0, 0) while waiting for that owner's sync.
var _pending_spots: Dictionary = {}
## Local player section of the loaded save, until that body is placed.
var _saved_player: Dictionary = {}
var _saved_player_ready := false
## Called instead of SceneTree.quit() when set (tests).
var quit_hook := Callable()
var _join_address := ""
## Host and port of the last Join attempt. 0 / "" until one starts.
var _join_host := ""
var _join_port := 0
var _join_dial = JoinDial.new()


func _enter_tree() -> void:
	if OS.is_debug_build() and ResourceLoader.exists("res://dev_tools/install.gd"):
		load("res://dev_tools/install.gd").install(self)


func _ready():
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--check-params="):
			_check_server_params(arg.trim_prefix("--check-params="))
			return

	var api := multiplayer as SceneMultiplayer
	if api != null:
		api.peer_packet.connect(_map_join.receive.bind(self))
	var menu = $CanvasLayer2/MainMenu
	menu.new_player_joined.connect(add_player_joined)
	menu.join_cancelled.connect(_cancel_join)
	menu.join_retry_requested.connect(_start_join_attempt)
	$PlayerSessions.join_rejected.connect(_join_dial.on_rejected.bind(self), CONNECT_DEFERRED)
	get_node("World").child_entered_tree.connect(_on_world_child_entered)
	$QuitLayer/QuitPrompt.quit_confirmed.connect(quit_game)
	$QuitLayer/QuitPrompt.navigate_back = $CanvasLayer2/MainMenu.navigate_back
	var tree := get_tree()
	if tree.has_meta(REJOIN_HANDOFF):
		var details: Dictionary = tree.get_meta(REJOIN_HANDOFF)
		tree.remove_meta(REJOIN_HANDOFF)
		if details.get("automatic", false):
			menu.rejoin_after_resume.call_deferred(details)
		else:
			menu.show_disconnected(details)

	var server_port := server_port_from_args(args)
	if server_port == -1:
		push_error("dedicated server: --port must be a number from 1 to 65535")
		get_tree().quit(1)
	elif server_port > 0:
		var loaded := server_params_from_args(args)
		if loaded["error"] != "":
			push_error("dedicated server: " + loaded["error"])
			get_tree().quit(1)
		else:
			_dedicated_server.save_path = loaded["save_path"]
			for arg in args:
				if arg.begins_with("--save-as="):
					save_name = arg.trim_prefix("--save-as=")
			if (
				start_dedicated_server(
					server_port,
					loaded["params"],
					loaded.get("world"),
					loaded.get("fresh_world", false)
				)
				!= OK
			):
				get_tree().quit(1)


func _check_server_params(path: String) -> void:
	var loaded := server_params_from_args(PackedStringArray(["--params=" + path]))
	var error: String = loaded["error"]
	var params: MapGenParams = loaded["params"]
	if error.is_empty() and (params.starting_players < 1 or params.starting_players > 8):
		error = "starting_players must be from 1 to 8"
	if not error.is_empty():
		printerr("Dedicated params preflight failed: " + error)
		get_tree().quit(1)
		return
	var seed := params.altitude_seed
	var players := params.starting_players
	print("Dedicated params OK: seed %s, starting players %s" % [seed, players])
	get_tree().quit()


static func server_port_from_args(args: PackedStringArray) -> int:
	return WorldPersistence.server_port_from_args(args, PORT)


static func server_params_from_args(args: PackedStringArray) -> Dictionary:
	return WorldPersistence.load_server_input(args)


func start_dedicated_server(
	port: int, params: MapGenParams = null, saved_world: WorldSave = null, fresh_world := false
) -> Error:
	## Dedicated hosts have no local player and sync via the normal Join path.
	return _dedicated_server.boot(self, port, params, saved_world, fresh_world)


func _notification(what: int) -> void:
	_join_dial.on_application_notification(what, self)


func _process(delta: float) -> void:
	_join_dial.service(self)
	_dedicated_server.service(self, delta)
	_map_join.service(self)


func start_singleplayer(params: MapGenParams, profile, fresh_world := false) -> void:
	prepare_world(params, true, null, fresh_world)
	var sessions := $PlayerSessions
	if not fresh_world:
		profile.migrate_world_profile(sessions.name_for(1), sessions.appearance_for(1))
	sessions.set_host_name(profile.username)
	sessions.set_appearance(1, profile.appearance["color"], profile.appearance["emblem"])
	spawn_mobs()
	add_player(1)


func listen_server(port: int, websocket := false, password := "", reserve_seconds := -1) -> Error:
	var listener := DedicatedServer.listen(port, websocket, reserve_seconds >= 0)
	if listener["error"] != OK:
		return listener["error"]
	session_peer = listener["peer"]
	$PlayerSessions.configure_host(password, reserve_seconds)
	multiplayer.multiplayer_peer = session_peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(remove_player)
	return OK


func prepare_world(
	params: MapGenParams, with_castle: bool, saved_world: WorldSave = null, fresh_world := false
) -> void:
	fresh_world = fresh_world and saved_world == null and not MapGen.has_loaded_world()
	world_params = params.duplicate_params()
	world_params.ensure_seeds()
	get_node("/root/MapGen").params = world_params.duplicate_params()
	_apply_params_to_world(world_params)
	$PlayerSessions.has_local_host = with_castle
	_restore_loaded_world(saved_world)
	WorldOpening.prepare(
		$World/worldMap,
		world_params,
		with_castle,
		not _saved_player_ready,
		fresh_world,
		$PlayerSessions.island_homes
	)
	if not _saved_player_ready:
		get_node("/root/MapGen").params = world_params.duplicate_params()


func spawn_mobs() -> int:
	var world = get_node("World/worldMap")
	var origin: Vector2i = world.resolve_player_spawn()
	var rate: float = get_node("/root/GameSettings").mob_rate
	var traders := $World/Traders as TraderPost
	var gates: Array[Vector2i] = []
	for entry: Dictionary in world.placed_structures().values():
		if entry.get("start_castle", false):
			gates.append(entry.anchor + StartCastle.GATE_FRONT)
	if gates.is_empty() and $PlayerSessions.has_local_host:
		gates.append(origin)
	for gate in gates:
		traders.spawn_near(gate)
	return get_node("World/Mobs").spawn_for_world(world, origin, world_params.altitude_seed, rate)


func _restore_loaded_world(loaded: WorldSave = null) -> int:
	if loaded == null:
		loaded = MapGen.take_loaded_world(world_params)
	else:
		MapGen.clear_loaded_world()
		MapGen.apply_world_runtime(world_params, loaded)
	var world = get_node("World/worldMap")
	$PlayerSessions.load_progress(loaded)
	if loaded == null or world == null:
		$World/ProductionUpgrades.restore_stockpiles({})
		_saved_player_ready = false
		_saved_player = {}
		return 0
	$PlayerSessions.set_host_name(loaded.host_display_name)
	_saved_player = loaded.player.duplicate(true)
	_saved_player_ready = true
	return WorldPersistence.restore_edits(world, $World/Soldiers, loaded)


func save_world(name_to_save: String, path := "") -> Dictionary:
	if world_params == null or not multiplayer.is_server():
		return {"path": "", "error": "only the host can save a loaded world"}
	var player := _saved_player if _saved_player_ready else PlayerSave.capture(self)
	var world := WorldPersistence.capture(self, world_params, player)
	if not path.is_empty():
		return MapSave.save_world_to_path(world, path)
	return MapGen.save_world(world, name_to_save)


func _apply_params_to_world(params: MapGenParams) -> void:
	var world = get_node("World/worldMap")
	if world:
		world.apply_map_params(params)


func _land_spawn_position(for_player: Node = null, respawning := false) -> Vector2:
	var world = $World/worldMap
	var cell: Vector2i = world.resolve_player_spawn()
	if for_player != null:
		var peer_id := int(str(for_player.name))
		var home: Variant = $PlayerSessions.home_spawn(peer_id)
		if home == null and respawning:
			for placement: Dictionary in world.placed_structures().values():
				if StartCastle.belongs_to(placement, peer_id):
					home = placement["anchor"] + StartCastle.GATE_FRONT
					break
		if home is Vector2i:
			cell = (
				SpawnFinder.clear_spawn_origin(world, home, StartCastle.SEARCH_RADIUS)
				if respawning
				else home
			)
	var at: Vector2 = world.free_spawn_position(cell, _taken_spawn_spots(for_player))
	return at if WorldCellQueries.position_on_land(world, $World.to_global(at)) else Vector2.INF


func _taken_spawn_spots(except: Node) -> Array[Vector2]:
	## Where the living players other than except stand. Dead bodies have no
	## collision, so they do not take a spot.
	var taken: Array[Vector2] = []
	for child in get_node("World").get_children():
		if child is CharacterBody2D and child != except:
			var health = child.get_node_or_null("Health")
			if health == null or not health.is_dead():
				taken.append(child.position)
	return taken


func _place_own_player() -> void:
	## Apply the server-picked positions to client bodies that arrive at (0, 0).
	## Owner sync cannot place the local player, and the client's copies of
	## other bodies may be out of date. See _apply_player_spots (#352).
	if _own_spot != Vector2.INF:
		_pending_spots[str(multiplayer.get_unique_id())] = _own_spot
		_own_spot = Vector2.INF
	_apply_player_spots({})


func _player_spots() -> Dictionary:
	## Each player name -> position on this peer (the server's copies when
	## the host calls it).
	var spots := {}
	for child in get_node("World").get_children():
		if child is CharacterBody2D:
			spots[str(child.name)] = child.position
	return spots


func _apply_player_spots(spots: Dictionary) -> void:
	## Put each listed player on the given spot. Spots for players not yet
	## in the tree wait in _pending_spots until _on_world_child_entered.
	for key in spots:
		_pending_spots[str(key)] = spots[key]
	for key in _pending_spots.keys():
		var node = get_node_or_null("World/" + str(key))
		if node is CharacterBody2D:
			node.position = _pending_spots[key]
			node.reset_physics_interpolation()
			_pending_spots.erase(key)


func _on_world_child_entered(node: Node) -> void:
	# The map (with the spots) can reach a client before its players do.
	if not node is CharacterBody2D:
		return
	var key := str(node.name)
	if _pending_spots.has(key):
		node.position = _pending_spots[key]
		node.reset_physics_interpolation()
		_pending_spots.erase(key)
	elif key == str(multiplayer.get_unique_id()) and _own_spot != Vector2.INF:
		_place_own_player.call_deferred()


func _on_peer_connected(peer_id: int) -> void:
	if not PeerSend.is_open(multiplayer, peer_id):
		return
	$TuningSync.sync_to_peer(peer_id)
	add_player(peer_id)
	if has_node("World/%d" % peer_id) and PeerSend.is_open(multiplayer, peer_id):
		_sync_map_params_to_peer(peer_id)


func _sync_map_params_to_peer(peer_id: int) -> void:
	_map_join.sync_to_peer(peer_id, self, _player_spots)


@rpc("authority", "reliable", "call_remote")
func receive_join_complete() -> void:
	if PeerSend.websocket(session_peer) == null or _map_join.client_complete:
		_join_dial.snapshot_received = true


@rpc("authority", "reliable", "call_remote")
func receive_map_params(
	data: Dictionary,
	spot: Vector2,
	cuts: Dictionary,
	placements: Array,
	bridges: Array = [],
	spots: Dictionary = {},
	spawn_cell: Vector2i = Vector2i.ZERO
) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return  # only the host sends the map; the rpc mode already refuses others
	if PeerSend.websocket(session_peer) != null:
		_map_join.reset_client(true)
	var params = MapGenParams.new()
	params.from_dict(data)
	$CanvasLayer1/InGameMenu.set_server_version(str(data.get("server_build", "")).left(80))
	world_params = params
	get_node("/root/MapGen").params = params.duplicate_params()
	_apply_params_to_world(params)
	get_node("World/worldMap").replace_object_changes(cuts)  # the host's set, before the chunks are drawn again
	get_node("World/worldMap").replace_structures(placements)  # likewise, before the player is placed
	get_node("World/worldMap").replace_bridges(bridges)  # plank bridges (#297)
	_own_spot = spot
	_apply_player_spots(spots)  # other players' server spots (#352), before any draw
	_place_own_player()  # or once the player arrives, see _on_world_child_entered
	var world = get_node("World/worldMap")
	world.set_meta(&"resolved_spawn", spawn_cell)  # same cell the host planned mobs from
	world.player_spawned = false  # resume painting after walls and ruin membership arrive


@rpc("authority", "reliable", "call_remote")
func receive_player_spots(spots: Dictionary) -> void:
	## Host: a player just spawned (or moved onto its join spot). Remotes put
	## their copy on that spot at once (#352), so they never show (0, 0) while
	## waiting for the owner's MultiplayerSynchronizer.
	if multiplayer.get_remote_sender_id() != 1:
		return
	_apply_player_spots(spots)


@rpc("authority", "reliable", "call_remote")
func receive_join_cuts(cuts: Dictionary) -> void:
	## The rest of the host's cut list after receive_map_params (#354): added
	## to the cuts that message replaced, on the same reliable channel, so
	## they land before any later cut or regrowth.
	if multiplayer.get_remote_sender_id() != 1:
		return  # only the host sends the map; the rpc mode already refuses others
	get_node("World/worldMap").restore_object_changes(cuts)


func add_player(peer_id):
	var world = get_node("World/worldMap")
	var origin: Vector2i = world.resolve_player_spawn()
	var rate: float = get_node("/root/GameSettings").mob_rate
	var mobs: MobSpawner = get_node("World/Mobs")
	var opening := (
		world_params != null
		and mobs.opening_roster(world, origin, world_params.altitude_seed, rate)
	)
	var anchor: Variant = $PlayerSessions.place_starting_castle(int(peer_id))
	if not $PlayerSessions.can_spawn_player(int(peer_id)):
		return
	if anchor is Vector2i:
		$World/Traders.spawn_near(anchor + StartCastle.GATE_FRONT)
		var requests := get_node_or_null("World/StructureRequests")
		if requests != null:
			requests.publish_structure(StartCastle.structure().name, int(peer_id), anchor)
		# The castle can clear trees inside the mob scan. Replan the opening
		# set so a joiner's plan matches, before any death or other player.
		if opening:
			mobs.spawn_for_world(world, origin, world_params.altitude_seed, rate, false)
	if (
		not $PlayerSessions.island_homes.is_empty()
		and $PlayerSessions.home_spawn(int(peer_id)) == null
	):
		return
	var player = Player.instantiate()
	player.name = str(peer_id)
	var pose: Vector2 = $PlayerSessions.initial_position(
		int(peer_id), _land_spawn_position(player), _saved_player if _saved_player_ready else {}
	)
	if not pose.is_finite():
		player.free()
		return
	player.position = pose
	$World.add_child(player)
	if _saved_player_ready and player.name == "1":
		PlayerSave.apply(self, player, _saved_player)
		player.camera.force_update_scroll()
		world.restore_visible_ground(player.position)
		_saved_player_ready = false
		_saved_player = {}
	elif int(peer_id) != 1:
		PlayerSave.restore_gear(player.health, $PlayerSessions.progress_for(int(peer_id)))
	# Remotes' MultiplayerSpawner copies start at (0, 0) until the owner's
	# sync; send the server's spot so every peer draws them in place (#352).
	rpc("receive_player_spots", {str(peer_id): player.position})

	world.player_spawned = true


func add_player_joined(port: int = PORT, appearance: Variant = null):
	print("player_joined")
	var parsed: Dictionary = JoinAddress.parse(address_entry.text if address_entry != null else "")
	if not parsed["ok"]:
		_fail_join_address(str(parsed["error"]))
		return
	# A port in the field takes precedence. With a host-only field, keep
	# the port supplied by the caller.
	var host := str(parsed["host"])
	if parsed["explicit"]:
		port = int(parsed["port"])
	_join_host = host
	_join_port = port
	_join_address = str(parsed["endpoint"])
	_join_dial.prepare(self, parsed, appearance)
	_start_join_attempt()


func _start_join_attempt() -> void:
	world_params = null
	$CanvasLayer2/MainMenu.show_join_connecting(_join_address)
	_join_dial.begin(self)


func _on_connection_failed() -> void:
	if _join_dial.defers_failure():
		return
	_on_join_failed()


func _on_join_failed(timed_out := false) -> void:
	_cancel_join()
	$CanvasLayer2/MainMenu.show_join_failed(_join_address, _join_dial.transport_label(), timed_out)


func _cancel_join() -> void:
	_join_dial.abandon()
	_join_dial.set_closing(true)
	_close_join_peer()
	_join_dial.set_closing(false)


func _fail_join_address(message: String) -> void:
	_close_join_peer()
	get_node("CanvasLayer2/MainMenu").show_address_error(message)


func _close_join_peer() -> void:
	_map_join.reset_client()
	session_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	var world = get_node_or_null("World/worldMap")
	if world:
		world.player_spawned = false


func _on_server_disconnected() -> void:
	_join_dial.on_disconnected(self)


func leave_to_main_menu(rejoin := {}) -> void:
	_cancel_join()
	Tuning.reset_all()
	var tree := get_tree()
	if not rejoin.is_empty():
		tree.set_meta(REJOIN_HANDOFF, rejoin)
	if tree.reload_current_scene() != OK and not rejoin.is_empty():
		tree.remove_meta(REJOIN_HANDOFF)


func quit_game() -> void:
	## Quit from the quit prompt: close the network session first, as leaving
	## for the main menu does, so other players see this one leave.
	session_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if quit_hook.is_valid():
		quit_hook.call()
	else:
		get_tree().quit()


func remove_player(peer_id):
	_map_join.forget(peer_id)
	var player := get_node_or_null("/root/Flagoria/World/" + str(peer_id)) as Node2D
	$PlayerSessions.remember_disconnect(peer_id, player)
	if player:
		player.queue_free()
