extends SceneTree

const AttackAim = preload("res://Scripts/player/attack_aim.gd")
const MotionMetrics := preload("res://Scripts/net/websocket_motion_metrics.gd")
const SEED := 11
const CYCLE_SECONDS := 6.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args[0] == "fixture":
		_make_fixture(args[1], args[2].to_int())
	else:
		await _play(args[1], args[2].to_int(), args[3])


func _make_fixture(dir: String, players: int) -> void:
	var params := MapGenParams.make_defaults()
	params.altitude_seed = SEED
	params.moisture_seed = SEED
	params.temperature_seed = SEED
	params.items_seed = SEED
	params.starting_players = players
	params.biome_seed = SEED
	var world := WorldSave.new(params)
	for i in players:
		var key := Crypto.new().generate_rsa(2048)
		if key == null or key.save(dir.path_join("peer%d.key" % i)) != OK:
			quit(1)
			return
		var identity := key.save_to_string(true).sha256_text()
		world.client_progress[identity] = {"identity": identity, "wood": 1000}
	var result := MapSave.save_world_to_path(world, dir.path_join("world.json"))
	if result["error"] != "":
		printerr(result["error"])
	quit(int(result["error"] != ""))


func _play(dir: String, index: int, endpoint: String) -> void:
	if change_scene_to_file("res://flagoria_main.tscn") != OK:
		quit(1)
		return
	await process_frame
	await process_frame
	var game := current_scene
	game.get_node("PlayerSessions").key_path_override = dir.path_join("peer%d.key" % index)
	game.get_node("%JoinName").text = "Benchmark %d" % (index + 1)
	game.address_entry.text = endpoint
	var pose_ages: Dictionary[int, Array] = {}
	var world := game.get_node("World") as Node
	if endpoint.begins_with("ws://"):
		world.child_entered_tree.connect(_observe_pose.bind(pose_ages))
	var dial := Time.get_ticks_usec()
	game.add_player_joined()
	var player: Node2D
	while player == null:
		await process_frame
		if game.world_params != null and game.multiplayer.has_multiplayer_peer():
			player = game.get_node_or_null("World/%d" % game.multiplayer.get_unique_id())
	var stats := {
		"join_ms": (Time.get_ticks_usec() - dial) / 1000.0,
		"moved_px": 0.0,
		"walls_built": 0,
		"swings": 0,
		"walls_hit": 0,
	}
	_publish(dir.path_join("ready%d" % index), stats)
	var schedule := dir.path_join("start")
	while not FileAccess.file_exists(schedule):
		await process_frame
	var window := FileAccess.get_file_as_string(schedule).split(" ")
	var start := window[0].to_float()
	var duration := window[1].to_float()
	while Time.get_unix_time_from_system() < start:
		await process_frame
	pose_ages.clear()
	var map := game.get_node("World/worldMap") as TileMap
	var requests := game.get_node("World/StructureRequests") as StructureRequests
	var peer_id: int = game.multiplayer.get_unique_id()
	var refused: Dictionary[int, bool] = {}
	requests.wall_placement_result.connect(
		func(request_id: int, reason: String) -> void:
			if not reason.is_empty():
				refused[request_id] = true
	)
	var actions := ["ui_right", "ui_down", "ui_left", "ui_up"]
	var previous := ""
	var cycle := -1
	var target := Vector2i.MAX
	var attempted: Array[Vector2i] = []
	var request_id := 0
	var wall_hp := 0
	var hit := false
	var swing_at := 0.0
	var last := player.global_position
	while Time.get_unix_time_from_system() < start + duration:
		var elapsed := Time.get_unix_time_from_system() - start
		var phase := fposmod(elapsed, CYCLE_SECONDS)
		var next_cycle := int(elapsed / CYCLE_SECONDS)
		if next_cycle != cycle:
			cycle = next_cycle
			target = Vector2i.MAX
			attempted.clear()
			refused.clear()
			wall_hp = 0
			hit = false
			swing_at = 0.0
		var step := int(phase / 0.45)
		var action: String = actions[(index + cycle + step) % actions.size()] if step < 4 else ""
		if action != previous:
			if not previous.is_empty():
				Input.action_release(previous)
			if not action.is_empty():
				Input.action_press(action)
			previous = action
		if phase >= 2.0 and phase < 3.0 and (target == Vector2i.MAX or refused.erase(request_id)):
			request_id += 1
			target = _place_wall(map, requests, player.global_position, attempted, request_id)
			if target != Vector2i.MAX:
				attempted.append(target)
		if (
			wall_hp == 0
			and target != Vector2i.MAX
			and map.wall_state(target).get("owner", 0) == peer_id
		):
			wall_hp = map.wall_hp(target)
			stats.walls_built += 1
		if wall_hp > 0 and not hit and map.wall_hp(target) < wall_hp:
			hit = true
			stats.walls_hit += 1
		if phase >= 3.0 and phase >= swing_at:
			var towards := Vector2.DOWN
			if wall_hp > 0 and not hit:
				towards = map.to_global(map.map_to_local(target)) - player.global_position
			player.attack_toward(AttackAim.direction_name(towards), towards.angle())
			stats.swings += 1
			swing_at = phase + 0.8
		stats.moved_px += last.distance_to(player.global_position)
		last = player.global_position
		await process_frame
	if not previous.is_empty():
		Input.action_release(previous)
	if endpoint.begins_with("ws://"):
		stats["peer_id"] = peer_id
		stats["pose_ages_usec"] = pose_ages
	_publish(dir.path_join("result%d" % index), stats)
	while not FileAccess.file_exists(dir.path_join("stop")):
		await process_frame
	game.session_peer.close()
	game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	quit()


func _observe_pose(node: Node, ages: Dictionary[int, Array]) -> void:
	if node.has_signal("websocket_pose_applied"):
		var id := str(node.name).to_int()
		node.websocket_pose_applied.connect(
			func(sample_usec: int) -> void:
				var samples: Array = ages.get_or_add(id, [])
				samples.append(MotionMetrics.now_usec() - sample_usec)
		)


func _place_wall(
	map: TileMap,
	requests: StructureRequests,
	position: Vector2,
	attempted: Array[Vector2i],
	request_id: int
) -> Vector2i:
	var cell := map.local_to_map(map.to_local(position))
	var placer := ConstructionPlacer.new(map)
	for offset in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
		var target: Vector2i = cell + offset
		if target in attempted:
			continue
		if not placer.can_place_geometry(BuildCosts.WALL_BLOCK, [target]).is_empty():
			continue
		if requests.place(BuildCosts.WALL_BLOCK, [target], 0, request_id):
			return target
	return Vector2i.MAX


func _publish(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)
