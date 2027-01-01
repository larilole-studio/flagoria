extends "res://tests/helpers/probe_base.gd"
## One peer of a multi-peer spawn session, run as its own headless process by
## test_spawn_late_join in tests/world/test_spawn.gd.
##   -- --port=N --out=PATH              join localhost:N through the Join path
##   -- --port=N --out=PATH --host       listen host with its own player
##   -- --port=N --out=PATH --dedicated  dedicated server, no player
## Every 100 ms it writes PATH (JSON): its peer id, the spawn point, every
## player's position and respawn count as this peer sees them, the last
## respawn spot its own player was sent and, on the server, the spot it
## picked for each player that joined, how many deaths its own player had
## and the first engine errors this process logged. It quits once PATH.stop
## exists. The server also kills every player in one frame once PATH.kill
## exists, so they all respawn together, and
## again each time the text in PATH.kill changes. While PATH.walk exists,
## this peer holds the input action named in it (for example ui_right), so
## its own player walks through the normal movement code. PATH.leave quits
## through the game session. PATH.silence pauses multiplayer polling without
## closing the connection. --profile=PATH keeps an identity across runs.

const PeerSend := preload("res://Scripts/net/peer_send.gd")

var _id := 0
var _picked := {}
var _respawned_at := Vector2.INF
var _origin := Vector2.INF
var _kill_text = null
var _deaths := 0
var _walking := ""
var _points_before_map := false
var _map_packets := 0
var _map_packet_max := 0
var _max_buffered := 0
var _min_map_headroom := -1
var _pvp_command := ""
var _join_result := ""
var _issued_invite := ""
var _upgrade_msec := -1
var _movement_msec := -1
var _join_position := Vector2.INF


func _run() -> void:
	var mode := (
		"host" if has_option("--host") else ("dedicated" if has_option("--dedicated") else "join")
	)
	var main = await open_game(mode != "join")
	if main == null:
		printerr("late_join_probe: needs --port=N, --out=PATH and the main scene")
		quit(1)
		return
	var world: Node = main.get_node("World")
	if mode != "join":
		# The server sets a player's spot before adding it to the tree.
		world.child_entered_tree.connect(
			func(node: Node) -> void:
				if node is CharacterBody2D:
					_picked[str(node.name)] = [node.position.x, node.position.y]
		)
	var websocket := has_option("--websocket")
	if mode == "host":
		if host_game(main, _session_params(main)) == OK:
			host_listening()
	elif mode == "dedicated":
		var params := _session_params(main)
		if has_option("--island-homes"):
			params.starting_players = 2
		OS.set_environment("FLAGORIA_SERVER_TRANSPORT", "websocket" if websocket else "enet")
		if has_option("--seat-hold"):
			OS.set_environment("FLAGORIA_SEAT_RESERVATION_SECONDS", option("--seat-hold"))
		if has_option("--invite-fixture"):
			OS.unset_environment("FLAGORIA_SERVER_REQUIRE_INVITE")
		if websocket:
			OS.set_environment("FLAGORIA_WEBSOCKET_BIND", "127.0.0.1")
		var result: int
		if has_option("--load-world"):
			var saved: WorldSave = MapSave.load_world(option("--load-world"))["world"]
			if saved == null:
				quit(1)
				return
			result = main.start_dedicated_server(probe_port, params, saved)
		elif has_option("--populated-map"):
			var saved := _save_fixture(world.get_node("worldMap"), params)
			if saved == null:
				quit(1)
				return
			result = main.start_dedicated_server(probe_port, params, saved)
		elif has_option("--fresh-world"):
			result = main.start_dedicated_server(probe_port, params, null, true)
		else:
			result = host_dedicated(main, params)
		if result == OK:
			if has_option("--populated-map"):
				main.session_peer.map_join_message_sent.connect(_record_map_headroom)
			if has_option("--pvp"):
				park_mobs(main)
				world.get_node("Mobs").set_physics_process(false)
			host_listening()
	else:
		if has_option("--profile"):
			main.get_node("PlayerSessions").key_path_override = option("--profile")
		main.get_node("%JoinName").text = option("--name")
		if websocket:
			main.address_entry.text = "ws://127.0.0.1:%d" % probe_port
		if has_option("--slow-reader"):
			main.multiplayer.peer_packet.connect(_record_map_packet)
			create_timer(0.25).timeout.connect(_poll_slow_reader.bind(main))
			multiplayer_poll = false
		if has_option("--measure-join"):
			process_frame.connect(_sample_join_timing.bind(main))
		if has_option("--observe-join") or has_option("--invite-fixture"):
			var api := main.multiplayer as SceneMultiplayer
			api.connected_to_server.connect(func() -> void: _join_result = "connected")
			main.get_node("PlayerSessions").join_rejected.connect(
				func(message: String) -> void:
					_join_result = "refused" if has_option("--invite-fixture") else message
			)
			api.peer_authentication_failed.connect(
				func(peer: int) -> void:
					if peer == 1 and _join_result.is_empty():
						_join_result = "refused"
			)
		if has_option("--invite"):
			_enter_invite(main)
		var appearance := (
			{"color": "gold", "emblem": "diamond"} if has_option("--home-appearance") else {}
		)
		await HostListen.join_when_host_listening(main, probe_port, probe_out, appearance)
	var points := main.get_node_or_null("Points") as Points
	if points:
		# The kill snapshot must not ride ahead of the map: totals_received
		# before world_params means this peer got points first.
		points.totals_received.connect(
			func() -> void:
				if main.world_params == null:
					_points_before_map = true
		)
	if _join_result != "refused":
		_id = main.multiplayer.get_unique_id()
	if has_option("--heartbeat"):
		await _run_heartbeat(main, mode == "dedicated")
		return
	var invites: Node = main.get_node("PlayerSessions/PlayerInvites")
	if has_option("--invite-fixture"):
		invites.invite_issued.connect(
			func(_name: String, code: String) -> void: _issued_invite = code
		)
	var wall_path := probe_out.get_base_dir().path_join("wall-target")
	var build_requested := false
	var trade_stage := ""
	var budget := WaitBudget.new(90000)
	var fixture_admin := mode == "dedicated" and has_option("--fixture-admin")
	var sessions = main.get_node("PlayerSessions")
	var checkpoint := probe_out + ".checkpoint"
	var home_owners := probe_out + ".home-owners"
	var invite_request := probe_out + ".invite"
	var defense_raid := probe_out + ".defense-raid"
	while game_active(main, budget):
		if fixture_admin:
			for peer_id in main.multiplayer.get_peers():
				if world.has_node(str(peer_id)) and not sessions.is_admin(peer_id):
					sessions.set_admin(peer_id, true)
			if FileAccess.file_exists(defense_raid):
				_spawn_defense_raider(world, defense_raid)
		if has_option("--invite-fixture") and FileAccess.file_exists(invite_request):
			invites.request_issue_invite(FileAccess.get_file_as_string(invite_request), 0)
			DirAccess.remove_absolute(invite_request)
		if mode == "dedicated" and FileAccess.file_exists(checkpoint):
			var path := FileAccess.get_file_as_string(checkpoint)
			var result: Dictionary = main.save_world("", path)
			if not result["error"].is_empty():
				push_error(result["error"])
			DirAccess.remove_absolute(checkpoint)
		if mode == "dedicated" and FileAccess.file_exists(home_owners):
			var owners: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(home_owners))
			_set_home_owners(world, owners)
			DirAccess.remove_absolute(home_owners)
		if FileAccess.file_exists(probe_out + ".leave"):
			_write(main, world)
			main.quit_game()
			return
		if FileAccess.file_exists(probe_out + ".silence"):
			paused = true
			multiplayer_poll = false
		var me: Node = world.get_node_or_null(str(_id))
		if me and not me.health.respawned.is_connected(_on_respawned):
			me.health.respawned.connect(_on_respawned)
			me.health.health_changed.connect(_on_health_changed)
		if (
			mode != "join"
			and FileAccess.file_exists(probe_out + ".kill")
			and FileAccess.get_file_as_string(probe_out + ".kill") != _kill_text
		):
			_kill_text = FileAccess.get_file_as_string(probe_out + ".kill")
			for child in world.get_children():
				if child is CharacterBody2D:
					child.health.set_health_now(0)
		var walk := (
			FileAccess.get_file_as_string(probe_out + ".walk").strip_edges()
			if FileAccess.file_exists(probe_out + ".walk")
			else ""
		)
		if walk != _walking:
			if _walking != "":
				Input.action_release(_walking)
			if walk != "" and InputMap.has_action(walk):
				Input.action_press(walk)
			_walking = walk
		if me and has_option("--pvp") and _origin.is_finite():
			_run_pvp_command(me)
		if websocket and main.multiplayer.is_server() and has_option("--pvp"):
			_limit_pvp_observer(main)
		if (
			websocket
			and me
			and not build_requested
			and FileAccess.file_exists(probe_out + ".build")
		):
			build_requested = true
			await _build_wall(main, me, wall_path)
		if has_option("--populated-map") and main.multiplayer.is_server():
			var transport := PeerSend.websocket(main.session_peer)
			for peer_id: int in main.multiplayer.get_peers():
				var socket := transport.get_peer(peer_id)
				if socket:
					_max_buffered = maxi(
						_max_buffered, socket.get_current_outbound_buffered_amount()
					)
		var trade_path := probe_out + ".trade"
		if me and has_option("--trader-purchases") and FileAccess.file_exists(trade_path):
			var command := FileAccess.get_file_as_string(trade_path)
			if not command.is_empty() and command != trade_stage:
				trade_stage = command
				await _trade_at_home(main, me, command)
		if snapshot_due(main):
			_write(main, world)
		await process_frame
	finish(main, func() -> void: _write(main, world))


func _run_heartbeat(main: Node, hosting: bool) -> void:
	var budget := WaitBudget.new(90000)
	var interval := option("--heartbeat").to_float()
	var native_intervals := {}
	var last_state := {}
	var client_socket: WebSocketPeer
	_heartbeat_event("ready", {"id": _id})
	while game_active(main, budget):
		var api := main.multiplayer
		var live := api.get_peers()
		var players := peer_positions(main).keys()
		for peer_id: int in live:
			if native_intervals.has(str(peer_id)):
				continue
			if hosting:
				if str(peer_id) not in players:
					continue
			elif peer_id != 1 or not main.get_node("CanvasLayer1").visible:
				continue
			var socket := PeerSend.websocket(api.multiplayer_peer).get_peer(peer_id)
			native_intervals[str(peer_id)] = socket.heartbeat_interval
			socket.heartbeat_interval = interval
			if not hosting:
				client_socket = socket
		var state := {
			"live": Array(live), "players": players, "intervals": native_intervals.duplicate()
		}
		if state != last_state:
			_heartbeat_event("state", state)
			last_state = state
		if client_socket and FileAccess.file_exists(probe_out + ".silence"):
			if multiplayer_poll:
				multiplayer_poll = false
				_heartbeat_event(
					"paused", {"open": client_socket.get_ready_state() == WebSocketPeer.STATE_OPEN}
				)
			if FileAccess.file_exists(probe_out + ".resume"):
				var was_open := client_socket.get_ready_state() == WebSocketPeer.STATE_OPEN
				api.poll()
				_heartbeat_event(
					"first_poll",
					{
						"was_open": was_open,
						"closed": client_socket.get_ready_state() == WebSocketPeer.STATE_CLOSED,
					}
				)
				break
		await process_frame
	if hosting:
		quit(1)
		return

	var rejoin_offered := await wait_for_state(
		func() -> bool:
			if current_scene == null:
				return false
			var retry := (
				current_scene.get_node_or_null(
					"CanvasLayer2/MainMenu/JoinOverlay/Rows/Actions/Retry"
				)
				as Button
			)
			return retry != null and retry.is_visible_in_tree() and retry.text == "Rejoin",
		3000
	)
	_heartbeat_event("rejoin", {"offered": rejoin_offered})
	quit(int(not rejoin_offered))


func _heartbeat_event(event: String, data: Dictionary) -> void:
	print(
		"HEARTBEAT ", JSON.stringify({"event": event, "data": data, "errors": _errors.snapshot()})
	)


func _limit_pvp_observer(main: Node) -> void:
	var command := probe_out + ".saturate"
	if not FileAccess.file_exists(command):
		return
	var peer := FileAccess.get_file_as_string(command).to_int()
	DirAccess.remove_absolute(command)
	if peer in main.multiplayer.get_peers():
		PeerSend.websocket(main.session_peer).get_peer(peer).outbound_buffer_size = 1


func _run_pvp_command(player: Node2D) -> void:
	var path := probe_out + ".pvp"
	if not FileAccess.file_exists(path):
		return
	var command := FileAccess.get_file_as_string(path)
	if command == _pvp_command:
		return
	_pvp_command = command
	match command:
		"left":
			player.position = _origin
		"right", "return":
			player.position = _origin + Vector2(16, 0)
		"swing_far", "swing_right":
			player.attack_toward("Right")
		"swing_left":
			player.attack_toward("Left")


func _trade_at_home(main: Node, player: Node2D, command: String) -> void:
	var panel := main.get_node("CanvasLayer1/TraderPanel") as TraderPanel
	if command == "buy":
		var bombs := panel.get_node("Body/Bombs") as Button
		if panel.visible and not bombs.disabled:
			bombs.pressed.emit()
		return
	if not await fund_fixture(main, Vector2i(5, 0)):
		return
	var merchant: Mob
	for child in main.get_node("World/Traders").get_children():
		if child is Mob and player.global_position.distance_to(child.global_position) < 128.0:
			merchant = child
			break
	if merchant == null:
		return
	var action := "ui_right" if merchant.position.x > player.position.x else "ui_left"
	Input.action_press(action)
	var close_enough := await wait_for_state(
		func() -> bool: return player.global_position.distance_to(merchant.global_position) <= 40.0,
		3000
	)
	Input.action_release(action)
	if not close_enough:
		return
	var at := merchant.get_global_transform_with_canvas() * Vector2(0, -8)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.pressed = pressed
		event.position = at
		root.push_input(event, true)


func _enter_invite(main: Node) -> void:
	var entry := main.get_node_or_null("%JoinInviteCode") as LineEdit
	if entry == null:
		entry = LineEdit.new()
		entry.name = "JoinInviteCode"
		main.add_child(entry)
		entry.owner = main
		entry.unique_name_in_owner = true
	entry.text = option("--invite")


func _build_wall(main: Node, player: Node2D, wall_path: String) -> void:
	var map := main.get_node("World/worldMap") as TileMap
	var origin := map.local_to_map(map.to_local(player.global_position))
	var placer := ConstructionPlacer.new(map)
	var requests := main.get_node("World/StructureRequests") as StructureRequests
	if not await fund_fixture(main, Vector2i(4, 0)):
		return
	for offset in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
		var cell: Vector2i = origin + offset
		if (
			map.has_wall(cell)
			or not placer.can_place_geometry(BuildCosts.WALL_BLOCK, [cell]).is_empty()
		):
			continue
		if requests.place(BuildCosts.WALL_BLOCK, [cell]):
			var file := FileAccess.open(wall_path, FileAccess.WRITE)
			if file:
				file.store_var(cell)
			return


func _set_home_owners(world: Node, owners: Dictionary) -> void:
	var map := world.get_node("worldMap") as TileMap
	var placements: Dictionary = map.placed_structures()
	# Set up captured castles while keeping the profile-to-home assignments intact.
	for placement: Dictionary in placements.values():
		var home := str(placement.get("home_owner", 0))
		if placement.get("start_castle", false) and owners.has(home):
			placement["owner"] = int(owners[home])
	map.replace_structures(StructureSaves.sync_rows(placements, true))
	var capture := world.get_node("TowerCapture") as TowerCapture
	for peer: int in world.multiplayer.get_peers():
		capture.sync_to_peer(peer)


func _spawn_defense_raider(world: Node, command: String) -> void:
	var coords := FileAccess.get_file_as_string(command).split_floats(",")
	DirAccess.remove_absolute(command)
	if coords.size() != 2:
		return
	var mobs: MobSpawner = world.get_node("Mobs")
	var map: TileMap = world.get_node("worldMap")
	var cell := Vector2i(int(coords[0]), int(coords[1]))
	var pos := mobs.to_local(map.to_global(map.map_to_local(cell)))
	var raider := (
		mobs.spawner.spawn(
			{"name": "DefensePopupRaider", "type": MobCatalog.SLIME, "pos": pos, "seed": 11}
		)
		as Mob
	)
	if raider != null:
		raider.hp = 1


func _session_params(main: Node) -> MapGenParams:
	var params: MapGenParams
	if has_option("--players"):
		params = main.get_script().server_params_from_args(OS.get_cmdline_user_args())["params"]
	else:
		params = root.get_node("MapGen").params.duplicate_params()
	params.altitude_seed = 11
	params.moisture_seed = 11
	params.temperature_seed = 11
	params.items_seed = 11
	params.biome_seed = 11
	if has_option("--pvp"):
		params.water_max_alt = -1.0
		params.tree_min_alt = 1.0
		params.bush_min_chance = 1.0
		params.biome_frequency = 0.0
	if has_option("--fog-rejoin"):
		params.chunk_width = 16
		params.chunk_height = 16
	return params


func _on_respawned(at: Vector2) -> void:
	_respawned_at = at


func _on_health_changed(current: int, _maximum: int) -> void:
	if current == 0:
		_deaths += 1


func _write(main: Node, world: Node) -> void:
	if _origin == Vector2.INF and main.world_params != null:
		var map = world.get_node("worldMap")
		_origin = map.map_to_local(map.resolve_player_spawn())
	var players := {}
	for child in world.get_children():
		if child is CharacterBody2D:
			players[str(child.name)] = {
				"pos": [child.position.x, child.position.y],
				"respawns": child.health.respawn_count,
			}
			if has_option("--pvp"):
				players[str(child.name)]["hp"] = child.health.health
				players[str(child.name)]["swinging"] = child.sword_active()
				if main.multiplayer.is_server():
					child.get_node("regen_timer").stop()
	var mobs: Array = []
	var mob_root := world.get_node_or_null("Mobs")
	if mob_root:
		for child in mob_root.get_children():
			mobs.append(str(child.name))
		mobs.sort()
	var points := main.get_node_or_null("Points") as Points
	var state := {
		"id": str(_id),
		"origin": [_origin.x, _origin.y] if _origin != Vector2.INF else null,
		"picked": _picked,
		"respawned_at":
		[_respawned_at.x, _respawned_at.y] if _respawned_at != Vector2.INF else null,
		"deaths": _deaths,
		"errors": _errors.snapshot(),
		"players": players,
		"mobs": mobs,
		"host_points": points.total_of(1) if points else 0,
		"points_before_map": _points_before_map,
	}
	if has_option("--island-homes") or has_option("--report-homes"):
		var map: TileMap = world.get_node("worldMap")
		var homes := {}
		var castle_owners := {}
		var castle_appearance := {}
		var unclaimed_homes := 0
		var sessions := main.get_node("PlayerSessions")
		for entry: Dictionary in map.placed_structures().values():
			if not entry.get("start_castle", false):
				continue
			var gate: Vector2i = entry.anchor + StartCastle.GATE_FRONT
			var at := map.map_to_local(gate)
			castle_owners[str(at)] = str(entry["owner"])
			castle_appearance[str(at)] = sessions.appearance_for(entry["owner"])
			if entry["owner"] == 0:
				unclaimed_homes += 1
			var owner := str(entry.get("home_owner", 0))
			if players.has(owner):
				homes[owner] = [at.x, at.y]
		var traders := {}
		for child in world.get_node("Traders").get_children():
			if child is Mob:
				traders[str(child.name)] = [child.position.x, child.position.y]
		state["traders"] = traders
		state["homes"] = homes
		state["castle_owners"] = castle_owners
		state["castle_appearance"] = castle_appearance
		state["unclaimed_homes"] = unclaimed_homes
		state["silent"] = not multiplayer_poll
	if has_option("--profile"):
		var own := world.get_node_or_null(str(_id)) as CharacterBody2D
		state["motion_stopped"] = (
			own != null and _walking.is_empty() and own.velocity == Vector2.ZERO
		)
		if own and has_option("--trader-purchases"):
			state["bombs"] = own.get_node("Health").bombs
			state["wood"] = BuildCosts.balance(main.get_node("Inventory")).x
			state["trade_open"] = main.get_node("CanvasLayer1/TraderPanel").visible
		if own and has_option("--fog-rejoin"):
			_sample_fog(main, world.get_node("worldMap"), own, state)
	if has_option("--observe-join") or has_option("--invite-fixture"):
		state["join_result"] = _join_result
	if has_option("--invite-fixture"):
		state["admin"] = _id > 1 and main.get_node("PlayerSessions").is_admin(_id)
		state["issued_invite"] = _issued_invite
	if has_option("--websocket"):
		var path := probe_out.get_base_dir().path_join("wall-target")
		if FileAccess.file_exists(path):
			var file := FileAccess.open(path, FileAccess.READ)
			if file and file.get_length() > 0:
				var cell: Variant = file.get_var()
				var map := world.get_node("worldMap") as TileMap
				for row: Array in map.free_wall_cells(true):
					if row[0] == cell:
						state["built_wall"] = [cell.x, cell.y, str(row[1])]
						break
	if has_option("--populated-map"):
		var map: TileMap = world.get_node("worldMap")
		var walls: Array = map.free_wall_cells(true)
		walls.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var cuts: Dictionary = map.cut_changes()
		var cut_count := 0
		for chunk: Dictionary in cuts.values():
			for key in chunk:
				chunk[key].erase("age")
				cut_count += 1
		var params: Dictionary = main.world_params.to_dict() if main.world_params else {}
		var rows := [walls, map.bridges_for_sync(), cuts, map.structures_for_sync(true), params]
		state["map_digest"] = JSON.stringify(rows).sha256_text()
		state["map_bytes"] = var_to_bytes(rows).size()
		state["map_counts"] = [walls.size(), rows[1].size(), cut_count, rows[3].size()]
		state["map_playable"] = (
			map.player_spawned
			and main.world_params != null
			and main.get_node("CanvasLayer1").visible
		)
		state["map_packets"] = _map_packets
		state["map_packet_max"] = _map_packet_max
		state["max_buffered"] = _max_buffered
		state["min_map_headroom"] = _min_map_headroom
	if has_option("--measure-join") and not main.multiplayer.is_server():
		var chart: MapChart = main.get_node("CanvasLayer1/MapChart")
		state["join_movement_msec"] = _movement_msec
		state["saved_chart_restored"] = chart.explored.is_explored(Vector2i(190, 190))
	write_result(state)


func _sample_join_timing(main: Node) -> void:
	if not is_instance_valid(main) or _movement_msec >= 0:
		return
	if _upgrade_msec < 0:
		var transport := PeerSend.websocket(main.session_peer)
		if (
			transport == null
			or transport.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED
		):
			return
		var socket := transport.get_peer(1)
		if socket == null or socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
			return
		_upgrade_msec = Time.get_ticks_msec()
	if main.world_params == null:
		return
	var hero := (
		main.get_node_or_null("World/%d" % main.multiplayer.get_unique_id()) as CharacterBody2D
	)
	if hero == null:
		return
	if not _join_position.is_finite():
		_join_position = hero.position
		Input.action_press("ui_right")
	elif main.get_node("CanvasLayer1").visible and hero.position.distance_to(_join_position) >= 4.0:
		_movement_msec = Time.get_ticks_msec() - _upgrade_msec
		Input.action_release("ui_right")


func _sample_fog(main: Node, map: TileMap, own: Node2D, state: Dictionary) -> void:
	var chart: MapChart = main.get_node("CanvasLayer1/MapChart")
	var origin := map.local_to_map(map.to_local(own.global_position))
	if has_option("--fog-witness"):
		var coordinates := option("--fog-witness").split(",")
		var witness := Vector2i(int(coordinates[0]), int(coordinates[1]))
		state["witness_charted"] = chart.explored.is_explored(witness)
		state["witness_drawn"] = map.is_drawn(witness)
		return
	state["chart_ready"] = chart.explored.is_explored(origin)
	# Eleven cells out is beyond both the fixture's draw window and the
	# parchment reveal radius. The original client can only have uncovered
	# these cells from an earlier position.
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var cell: Vector2i = origin + direction * 11
		if map.is_drawn(cell) and chart.explored.is_explored(cell):
			state["fog_witness"] = [cell.x, cell.y]
			return


func _record_map_headroom(headroom: int) -> void:
	_min_map_headroom = headroom if _min_map_headroom == -1 else mini(_min_map_headroom, headroom)


func _record_map_packet(peer_id: int, packet: PackedByteArray) -> void:
	if peer_id == 1:
		_map_packets += 1
		_map_packet_max = maxi(_map_packet_max, packet.size() + 5)


func _poll_slow_reader(main: Node) -> void:
	if is_instance_valid(main):
		var reading := _map_packets == 0 or FileAccess.file_exists(probe_out + ".resume")
		if main.get_node("CanvasLayer1").visible:
			reading = FileAccess.file_exists(probe_out + ".finish")
		if reading and main.multiplayer.has_multiplayer_peer():
			main.multiplayer.poll()
		create_timer(0.25).timeout.connect(_poll_slow_reader.bind(main))


func _save_fixture(map: TileMap, params: MapGenParams) -> WorldSave:
	map.apply_map_params(params)
	var saved := WorldSave.new(params)
	var origin: Vector2i = map.resolve_player_spawn()
	var tower := StructurePlacer.load_named("tower_wood")
	var reserved := {}
	for distance in [5, 56]:
		for side in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var anchor: Vector2i = origin + side * distance
			var footprint := StructurePlacer.footprint(tower, anchor)
			if footprint.keys().all(
				func(cell: Vector2i) -> bool: return WorldCellQueries.on_land(map, cell)
			):
				var rows: Dictionary = saved.structures.get_or_add(WorldSave.chunk_key(anchor), {})
				rows[WorldSave.cell_key(anchor)] = {"structure": "tower_wood", "owner": 1}
				reserved.merge(footprint)
				break
	var wall_count := 0
	var bridge_count := 0
	var cut_count := 0
	for y in range(-96, 97):
		for x in range(-96, 97):
			var offset := Vector2i(x, y)
			if offset.length_squared() < 144:
				continue
			var cell := origin + offset
			if reserved.has(cell):
				continue
			var chunk := WorldSave.chunk_key(cell)
			var key := WorldSave.cell_key(cell)
			if bridge_count < 80 and map.predict_cell(cell)[0] == TileCatalog.WATER:
				var edits: Dictionary = saved.tile_edits.get_or_add(chunk, {})
				edits[key] = {"tile": "BRIDGE_PLANK_H"}
				bridge_count += 1
			elif cut_count < 40 and map.tree_cuts.grown(cell) != null:
				var cuts: Dictionary = saved.object_changes.get_or_add(chunk, {})
				cuts[key] = {"cut": map.tree_cuts.grown(cell).save_key, "age": 10}
				cut_count += 1
			elif wall_count < 2200 and WorldCellQueries.on_land(map, cell):
				var structures: Dictionary = saved.structures.get_or_add(chunk, {})
				structures[key] = {"wall": "palisade", "hp": 11}
				wall_count += 1
			if [wall_count, bridge_count, cut_count] == [2200, 80, 40]:
				break
		if [wall_count, bridge_count, cut_count] == [2200, 80, 40]:
			break
	var path := probe_out + ".world"
	if MapSave.save_world_to_path(saved, path)["error"] != "":
		return null
	return MapSave.load_world(path)["world"]
