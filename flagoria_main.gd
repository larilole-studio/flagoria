extends Node2D

const JoinAddress = preload("res://Scripts/net/join_address.gd")
const JoinDial = preload("res://Scripts/net/join_dial.gd")
const SavedServers = preload("res://Scripts/shell/saved_servers.gd")
const StarterSupply = preload("res://Scripts/world/starter_supply.gd")
const PORT = 9786
## Most cuts in one join message (#354); see _sync_map_params_to_peer.
const JOIN_CUTS_PER_MESSAGE := 500
var enet_peer = ENetMultiplayerPeer.new()
## UDP port the main menu's Host button listens on.
var host_port := PORT
const Player = preload("res://Scripts/player/character_body_2d.tscn")
@onready var address_entry: LineEdit = %AddressEntry
var world_params: MapGenParams
## The world save this match writes. Empty until Host or Load chooses one.
var save_name := ""
## Client: the spot the server picked for its own player, until it is placed.
var _own_spot := Vector2.INF
## Server spots for players not yet spawned here (#352). Applied in
## _apply_player_spots / _on_world_child_entered so a late joiner never draws
## another player at (0, 0) while waiting for that owner's sync.
var _pending_spots: Dictionary = {}
## Player section of the save this host is starting, until that body is placed.
var _saved_player: Dictionary = {}
var _saved_player_ready := false
## Called instead of SceneTree.quit() when set (tests).
var quit_hook := Callable()
## Address last passed to create_client; used by the join-failed message (#348).
var _join_address := ""
## Host and port of the last Join attempt. 0 / "" until one starts.
var _join_host := ""
var _join_port := 0
var _join_dial = JoinDial.new()
## Dedicated server only: SIGTERM writes a byte to this file.
var _dedicated := false
var _server_quit_path := ""
var _server_shutdown_started := false


func _ready():
	get_node("CanvasLayer2/MainMenu").connect(
		"new_server_created", func(params: MapGenParams) -> void: setup_server(params, host_port)
	)
	get_node("CanvasLayer2/MainMenu").connect("new_player_added", add_player)
	get_node("CanvasLayer2/MainMenu").connect("new_player_joined", add_player_joined)
	get_node("World").child_entered_tree.connect(_on_world_child_entered)
	$QuitLayer/QuitPrompt.quit_confirmed.connect(quit_game)
	$QuitLayer/QuitPrompt.navigate_back = $CanvasLayer2/MainMenu.navigate_back

	var args := OS.get_cmdline_user_args()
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
			for arg in args:
				if arg.begins_with("--save-as="):
					save_name = arg.trim_prefix("--save-as=")
			if start_dedicated_server(server_port, loaded["params"], loaded.get("world")) != OK:
				get_tree().quit(1)


static func server_port_from_args(args: PackedStringArray) -> int:
	## Port for `-- --server [--port N]`, 0 without --server, -1 for a bad port.
	if not args.has("--server"):
		return 0
	var port_text := str(PORT)
	for i in args.size():
		if args[i] == "--port":
			port_text = args[i + 1] if i + 1 < args.size() else ""
		elif args[i].begins_with("--port="):
			port_text = args[i].trim_prefix("--port=")
	if not port_text.is_valid_int() or port_text.to_int() < 1 or port_text.to_int() > 65535:
		return -1
	return port_text.to_int()


static func server_params_from_args(args: PackedStringArray) -> Dictionary:
	## Map params for `--params <file>` or `--params=<file>`, a map save
	## (MapSave). {"params": MapGenParams, or null without --params, "error"}.
	var path := ""
	for i in args.size():
		if args[i] == "--params":
			path = args[i + 1] if i + 1 < args.size() else ""
			if path == "" or path.begins_with("--"):
				return {"params": null, "error": "--params needs a map save file"}
		elif args[i].begins_with("--params="):
			path = args[i].trim_prefix("--params=")
			if path == "":
				return {"params": null, "error": "--params needs a map save file"}
	if path == "":
		return {"params": null, "error": ""}
	var loaded := MapSave.load_world(path)
	var world: WorldSave = loaded["world"]
	return {
		"params": world.params if world != null else null, "error": loaded["error"], "world": world
	}


func start_dedicated_server(
	port: int, params: MapGenParams = null, saved_world: WorldSave = null
) -> Error:
	## Host with `params` (the active MapGen params when null) and no local
	## player or menu. Remote clients join and receive the params through the
	## normal Join path.
	get_node("CanvasLayer2/MainMenu").hide()
	get_node("/root/MusicPlayer").stop(0.0)  # no one listens on a dedicated server
	var err := setup_server(
		params if params != null else get_node("/root/MapGen").params, port, false, saved_world
	)
	if err != OK:
		push_error("dedicated server: cannot listen on UDP port %s (error %s)" % [port, err])
		return err
	get_node("World/worldMap").resolve_player_spawn()
	_install_server_quit()
	print("Dedicated server listening on UDP port %s" % port)
	return OK


func _install_server_quit() -> void:
	## Catch SIGTERM so a laptop `kill -TERM` closes ENet and exits 0.
	## The helper loads with the project. Its handler arms only when this
	## process was started with `--server`. Load status 2 means it is
	## already loaded, which is fine.
	_dedicated = true
	_server_quit_path = "/tmp/flagoria-server-quit-%d" % OS.get_process_id()
	var status := GDExtensionManager.load_extension(
		"res://addons/server_shutdown/server_shutdown.gdextension"
	)
	if (
		status != GDExtensionManager.LOAD_STATUS_OK
		and status != GDExtensionManager.LOAD_STATUS_ALREADY_LOADED
	):
		push_error("dedicated server: SIGTERM helper failed to load (status %s)" % status)


func _process(_delta: float) -> void:
	_join_dial.service(self)
	if not _dedicated or _server_shutdown_started or _server_quit_path == "":
		return
	if not FileAccess.file_exists(_server_quit_path):
		return
	var handle := FileAccess.open(_server_quit_path, FileAccess.READ)
	if handle == null or handle.get_length() <= 0:
		return
	_shutdown_dedicated()


func _shutdown_dedicated() -> void:
	## One log line, then exit 0 after the disconnect can leave the socket.
	if _server_shutdown_started:
		return
	_server_shutdown_started = true
	var exit_code := 0
	if not save_name.is_empty():
		var saved := save_world(save_name)
		if saved["error"] != "":
			push_error("dedicated server: " + saved["error"])
			exit_code = 1
	enet_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	print("Dedicated server stopped.")
	get_tree().create_timer(0.2).timeout.connect(func() -> void: get_tree().quit(exit_code))


func setup_server(
	params: MapGenParams, port: int = PORT, with_castle := true, saved_world: WorldSave = null
) -> Error:
	## Host applies the chosen map params locally, then syncs the full set to
	## joining peers. With `with_castle` (a host that plays), the host's
	## starting castle goes next to the spawn while it is still alone, before
	## the mobs (#271). A joining peer receives that castle with the map, and
	## the host places one for the peer outside the shared spawn (#278).
	world_params = params.duplicate_params()
	world_params.ensure_seeds()
	get_node("/root/MapGen").params = world_params.duplicate_params()
	_apply_params_to_world(world_params)
	_restore_loaded_world(saved_world)
	if with_castle and not StructureSaves.adopt_start_castle(get_node("World/worldMap"), 1):
		get_node("World/worldMap").place_start_castle(1)  # the host is peer 1

	if not _saved_player_ready:
		StarterSupply.populate(get_node("World/worldMap"), world_params)
		get_node("/root/MapGen").params = world_params.duplicate_params()

	var err: Error = $PlayerSessions.listen(enet_peer, port)
	multiplayer.multiplayer_peer = enet_peer
	# Send tuning on the reliable channel before the joining player's spawn.
	multiplayer.peer_connected.connect($TuningSync.sync_to_peer)
	multiplayer.peer_connected.connect(add_player)
	multiplayer.peer_connected.connect(_sync_map_params_to_peer)
	multiplayer.peer_disconnected.connect(remove_player)
	if err == OK:
		spawn_mobs()
	return err


func spawn_mobs() -> int:
	## Server only: place mobs and the trader near the starting area.
	var world = get_node("World/worldMap")
	var origin: Vector2i = world.resolve_player_spawn()
	var rate: float = get_node("/root/GameSettings").mob_rate
	$World/Traders.spawn_near(origin)
	return get_node("World/Mobs").spawn_for_world(world, origin, world_params.altitude_seed, rate)


func _restore_loaded_world(loaded: WorldSave = null) -> int:
	## After the params are applied and before any chunk is drawn or any
	## player spawns: put back the cuts, the plank bridges (#226) and the
	## structures and walls (#42) of the save MapGen.load_map_inputs read,
	## when this host is starting that world. The player section is kept
	## for the host body (add_player). Returns how many cuts, bridge cells,
	## placements and walls came back.
	if loaded == null:
		loaded = MapGen.take_loaded_world(world_params)
	else:
		MapGen.clear_loaded_world()
		MapGen.apply_world_runtime(world_params, loaded)
	var world = get_node("World/worldMap")
	$PlayerSessions.load_progress(loaded)
	if loaded == null or world == null:
		_saved_player_ready = false
		_saved_player = {}
		return 0
	$PlayerSessions.set_host_name(loaded.host_display_name)
	_saved_player = loaded.player.duplicate(true)
	_saved_player_ready = true
	var bridges: int = world.replace_bridges(BridgeBuilder.from_changes(loaded.tile_edits, world))
	var cuts: int = world.restore_object_changes(loaded.object_changes)
	return (
		cuts
		+ bridges
		+ StructureSaves.restore(loaded.structures, world)
		+ SoldierSaves.restore_world(loaded, get_node("World/Soldiers"))
	)  # after cuts: a structure clears its cells


func save_world(name_to_save: String) -> Dictionary:
	if world_params == null or not multiplayer.is_server():
		return {"path": "", "error": "only the host can save a loaded world"}
	var params := world_params.duplicate_params()
	params.day_night_cycle = DayNight.enabled
	var saved := WorldSave.new(params)
	var map: TileMap = $World/worldMap
	saved.tuning_overrides = Tuning.overrides_for_save()
	saved.object_changes = map.object_changes()
	saved.tile_edits = BridgeBuilder.to_changes(map.bridges_for_sync())
	saved.structures = StructureSaves.to_changes(map)
	SoldierSaves.capture_world(saved, self)
	saved.player = (
		_saved_player.duplicate(true) if _saved_player_ready else PlayerSave.capture(self)
	)
	$PlayerSessions.capture_save(saved)
	saved.clock_elapsed = DayNight.elapsed
	return MapGen.save_world(saved, name_to_save)


func _apply_params_to_world(params: MapGenParams) -> void:
	var world = get_node("World/worldMap")
	if world:
		world.apply_map_params(params)


func _land_spawn_position(for_player: Node = null) -> Vector2:
	var world = $World/worldMap
	var cell: Vector2i = world.resolve_player_spawn()
	var at: Vector2 = world.map_to_local(cell)
	if for_player != null:
		at = world.free_spawn_position(cell, _taken_spawn_spots(for_player))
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


func _sync_map_params_to_peer(peer_id: int) -> void:
	## Send the full parameter dictionary (not just seeds) so both players
	## share one map, with the spot add_player picked for the peer's player
	## and the host's tree and bush cuts in the world save format
	## (TreeCuts.to_changes), so a joining peer draws the same stumps. Later
	## cuts reach it through Interaction.apply_cut, sent after this on the
	## same reliable channel, and regrowth through
	## Interaction.apply_regrow_cells (#298).
	## The placed structures go too (StructurePlacer.to_sync), so the peer's
	## castles match the host's from its first frame, including the castle
	## add_player just placed for this peer (#278).
	## Placed plank bridges go too (BridgeBuilder.to_sync, #297).
	## Free-form walls, cities and on-demand buildings follow (#498, #26).
	## Tree cuts are batched across the map params and receive_join_cuts (#354).
	if world_params == null:
		return
	var player = get_node_or_null("World/" + str(peer_id))
	var spot: Vector2 = player.position if player else Vector2.INF
	var world = get_node("World/worldMap")
	var parts := WorldSave.split_changes(world.object_changes(), JOIN_CUTS_PER_MESSAGE)
	rpc_id(
		peer_id,
		"receive_map_params",
		world_params.to_dict(),
		spot,
		parts[0],
		world.structures_for_sync(true),
		world.bridges_for_sync(),
		_player_spots(),
		world.resolve_player_spawn()
	)
	$PlayerSessions.sync_to_peer(peer_id)
	$PlayerSessions.publish_names()
	var requests := get_node_or_null("World/StructureRequests")
	if requests != null:
		requests.sync_to_peer(peer_id)
	var cities := get_node_or_null("World/Cities")
	if cities != null:
		cities.sync_to_peer(peer_id)
	var capture := get_node_or_null("World/TowerCapture")
	if capture != null:
		capture.sync_to_peer(peer_id)
	for i in range(1, parts.size()):
		rpc_id(peer_id, "receive_join_cuts", parts[i])
	$World/TowerGuns.sync_to_peer(peer_id)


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
	var params = MapGenParams.new()
	params.from_dict(data)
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
	world.player_spawned = true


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
	if anchor is Vector2i:
		var requests := get_node_or_null("World/StructureRequests")
		if requests != null:
			requests.publish_structure(StartCastle.structure().name, int(peer_id), anchor)
		# The castle can clear trees inside the mob scan. Replan the opening
		# set so a joiner's plan matches, before any death or other player.
		if opening:
			mobs.spawn_for_world(world, origin, world_params.altitude_seed, rate, false)
	var player = Player.instantiate()
	player.name = str(peer_id)
	print("player added", player.name)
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
	# Remotes' MultiplayerSpawner copies start at (0, 0) until the owner's
	# sync; send the server's spot so every peer draws them in place (#352).
	rpc("receive_player_spots", {str(peer_id): player.position})

	world.player_spawned = true


func add_player_joined(port: int = PORT):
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
	_join_dial.begin(self)


func _on_join_connected() -> void:
	_join_dial.on_connected()
	SavedServers.remember(address_entry.text)


func _on_connection_failed() -> void:
	if _join_dial.defers_failure():
		return
	_on_join_failed()


func _on_join_failed() -> void:
	## Close the peer and put the main menu back with "Could not join …" (#348).
	_join_dial.abandon()
	_join_dial.set_closing(true)
	_close_join_peer()
	_join_dial.set_closing(false)
	var menu := get_node("CanvasLayer2/MainMenu")
	menu.show_join_failed(_join_address if _join_address != "" else "localhost")


func _fail_join_address(message: String) -> void:
	## The field is not a host or host:port. No ENet client is opened.
	_close_join_peer()
	get_node("CanvasLayer2/MainMenu").show_address_error(message)


func _close_join_peer() -> void:
	enet_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	var world = get_node_or_null("World/worldMap")
	if world:
		world.player_spawned = false


func _on_server_disconnected() -> void:
	## Host left mid-game: same return as the in-game Main menu button (#348).
	_join_dial.abandon()
	leave_to_main_menu()


func leave_to_main_menu() -> void:
	## Leave the match for the main menu (the in-game menu's Main menu).
	## Frees the port and resets world tuning before reloading the scene.
	enet_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	Tuning.reset_all()
	get_tree().reload_current_scene()


func quit_game() -> void:
	## Quit from the quit prompt: close the network session first, as leaving
	## for the main menu does, so other players see this one leave.
	enet_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if quit_hook.is_valid():
		quit_hook.call()
	else:
		get_tree().quit()


func remove_player(peer_id):
	var player := get_node_or_null("/root/Flagoria/World/" + str(peer_id)) as Node2D
	$PlayerSessions.remember_disconnect(peer_id, player)
	if player:
		player.queue_free()
