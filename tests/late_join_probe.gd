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
## through the game session. --profile=PATH keeps a client identity across runs.

var _id := 0
var _picked := {}
var _respawned_at := Vector2.INF
var _origin := Vector2.INF
var _kill_text = null
var _deaths := 0
var _walking := ""
var _points_before_map := false
var _join_result := ""
var _issued_invite := ""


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
		if host_game(main, _session_params()) == OK:
			host_listening()
	elif mode == "dedicated":
		var params := _session_params()
		if has_option("--island-homes"):
			params.starting_players = 2
		OS.set_environment("FLAGORIA_SERVER_TRANSPORT", "websocket" if websocket else "enet")
		if has_option("--invite-fixture"):
			OS.set_environment("FLAGORIA_SERVER_REQUIRE_INVITE", "1")
		if websocket:
			OS.set_environment("FLAGORIA_WEBSOCKET_BIND", "127.0.0.1")
		var saved: WorldSave
		if has_option("--load-world"):
			saved = MapSave.load_world(option("--load-world"))["world"]
			if saved == null:
				quit(1)
				return
		if main.start_dedicated_server(probe_port, params, saved) == OK:
			host_listening()
	else:
		if has_option("--profile"):
			main.get_node("PlayerSessions").key_path_override = option("--profile")
		if websocket:
			main.address_entry.text = "ws://127.0.0.1:%d" % probe_port
		if has_option("--username"):
			main.get_node("%JoinName").text = option("--username")
			var api := main.multiplayer as SceneMultiplayer
			api.connected_to_server.connect(func() -> void: _join_result = "connected")
			api.peer_authentication_failed.connect(
				func(peer: int) -> void:
					if peer == 1 and _join_result.is_empty():
						_join_result = "refused"
			)
		if has_option("--invite"):
			_enter_invite(main)
		await join_game(main)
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
	var invites: Node = main.get_node("PlayerSessions/PlayerInvites")
	if has_option("--invite-fixture"):
		invites.invite_issued.connect(
			func(_name: String, code: String) -> void: _issued_invite = code
		)
	var wall_path := probe_out.get_base_dir().path_join("wall-target")
	var build_requested := false
	var checkpoint := probe_out + ".checkpoint"
	var invite_request := probe_out + ".invite"
	var budget := WaitBudget.new(90000)
	while game_active(main, budget):
		if has_option("--invite-fixture") and FileAccess.file_exists(invite_request):
			invites.request_issue_invite(FileAccess.get_file_as_string(invite_request), 0)
			DirAccess.remove_absolute(invite_request)
		if mode == "dedicated" and FileAccess.file_exists(checkpoint):
			var path := FileAccess.get_file_as_string(checkpoint)
			var result: Dictionary = main.save_world("", path)
			if not result["error"].is_empty():
				push_error(result["error"])
			DirAccess.remove_absolute(checkpoint)
		if FileAccess.file_exists(probe_out + ".leave"):
			_write(main, world)
			main.quit_game()
			return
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
		if (
			websocket
			and me
			and not build_requested
			and FileAccess.file_exists(probe_out + ".build")
		):
			build_requested = true
			await _build_wall(main, me, wall_path)
		if snapshot_due(main):
			_write(main, world)
		await process_frame
	finish(main, func() -> void: _write(main, world))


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


func _session_params() -> MapGenParams:
	var params: MapGenParams = root.get_node("MapGen").params.duplicate_params()
	params.altitude_seed = 11
	params.moisture_seed = 11
	params.temperature_seed = 11
	params.items_seed = 11
	params.biome_seed = 11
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
	if has_option("--island-homes"):
		var map: TileMap = world.get_node("worldMap")
		var homes := {}
		for entry: Dictionary in map.placed_structures().values():
			var owner := str(entry.get("home_owner", 0))
			if players.has(owner):
				var gate: Vector2i = entry.anchor + StartCastle.GATE_FRONT
				var at := map.map_to_local(gate)
				homes[owner] = [at.x, at.y]
		state["homes"] = homes
	if has_option("--profile"):
		var own := world.get_node_or_null(str(_id)) as CharacterBody2D
		state["motion_stopped"] = (
			own != null and _walking.is_empty() and own.velocity == Vector2.ZERO
		)
	if has_option("--username"):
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
				if cell is Vector2i and world.get_node("worldMap").has_wall(cell):
					state["built_wall"] = [cell.x, cell.y]
	write_result(state)
