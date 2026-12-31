extends SceneTree
## Fixed-tick loopback gate for the production WebSocket pose and synchronizer paths.

const MotionMetrics := preload("res://Scripts/net/websocket_motion_metrics.gd")
const WebSocketServer := preload("res://Scripts/net/websocket_server_peer.gd")
const PLAYER := preload("res://Scripts/player/character_body_2d.tscn")
const SYNC_SCENES := [
	preload("res://Mobs/mob.tscn"),
	preload("res://Mobs/soldier.tscn"),
	preload("res://Mobs/spit_projectile.tscn"),
]
const SEED := 11
const WINDOW_TICKS := 90
const MAX_POSE_FRAMES := 41  # Two seconds at 20 Hz, with one boundary frame.
const MAX_SYNC_FRAMES := 41
const MAX_SOURCE_BYTES := 2800
const MAX_BYTES := 4500  # One hero and three coalesced NPC transforms per observer.
const SLOW_POLL_TICKS := 6

var _apis: Array[SceneMultiplayer] = []
var _worlds: Array[Node2D] = []
var _players: Array[CharacterBody2D] = []
var _metrics := MotionMetrics.new()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	multiplayer_poll = false
	Engine.physics_ticks_per_second = 45
	OS.set_environment("FLAGORIA_BENCHMARK_POSE", "1")
	if not await _connect_peers():
		printerr("FAIL motion gate: WebSocket peers did not connect")
		quit(1)
		return
	_make_fixture()
	# Wait for both observers to apply the initial pose and all three syncs.
	for tick in range(-120, 0):
		await physics_frame
		_poll(tick, 1)
		if _ready_to_measure():
			break
	if not _ready_to_measure():
		printerr("FAIL motion gate: fixture state did not replicate")
		quit(1)
		return
	var excessive := "--excess" in OS.get_cmdline_user_args()
	if excessive:
		Engine.time_scale = 3.0  # Exercise the same sender at one pose per physics tick.
	var max_ages := [0, 0]
	_metrics.peers.clear()
	for tick in WINDOW_TICKS:
		await physics_frame
		_players[1].position.x = tick
		_poll(tick, SLOW_POLL_TICKS)
		if tick >= SLOW_POLL_TICKS:
			for observer in 2:
				var applied := int(_players[observer + 2].position.x)
				max_ages[observer] = maxi(max_ages[observer], tick - applied)
	Engine.time_scale = 1.0
	var source: Dictionary = _metrics.peers.get(_apis[1].get_unique_id(), {})
	var source_frames: int = source.get("sync_frames", 0)
	var source_bytes: int = source.get("bytes", 0)
	print("Motion source: %d sync frames, %d bytes" % [source_frames, source_bytes])
	var ok := (
		source_frames > 0 and source_frames <= MAX_SYNC_FRAMES and source_bytes <= MAX_SOURCE_BYTES
	)
	if not ok:
		printerr("FAIL motion gate: source sync frames or bytes outside budget")
	for observer in 2:
		var peer := _apis[observer + 2].get_unique_id()
		var row: Dictionary = _metrics.peers.get(peer, {})
		var pose: int = row.get("pose_frames", 0)
		var sync_frames: int = row.get("sync_frames", 0)
		var bytes: int = row.get("bytes", 0)
		print(
			(
				"Motion observer %d: %d frames (%d pose, %d sync), %d bytes, max applied age %d ticks"
				% [observer + 1, pose + sync_frames, pose, sync_frames, bytes, max_ages[observer]]
			)
		)
		if pose > MAX_POSE_FRAMES and bytes > MAX_BYTES:
			printerr(
				(
					"FAIL motion gate: observer %d exceeded both the pose frame and byte budgets"
					% (observer + 1)
				)
			)
			ok = false
		elif pose > MAX_POSE_FRAMES or sync_frames > MAX_SYNC_FRAMES or bytes > MAX_BYTES:
			printerr(
				"FAIL motion gate: observer %d exceeded its frame or byte budget" % (observer + 1)
			)
			ok = false
		if pose < 38 or sync_frames == 0 or max_ages[observer] > [7, 11][observer]:
			printerr("FAIL motion gate: observer %d did not apply fresh poses" % (observer + 1))
			ok = false
	for api in _apis:
		api.multiplayer_peer.close()
	quit(int(not ok))


func _connect_peers() -> bool:
	var port_finder := TCPServer.new()
	if port_finder.listen(0, "127.0.0.1") != OK:
		return false
	var port := port_finder.get_local_port()
	port_finder.stop()
	var socket := WebSocketMultiplayerPeer.new()
	if socket.create_server(port, "127.0.0.1") != OK:
		return false
	var server := WebSocketServer.new(socket)
	server.packet_sent.connect(_metrics.record)
	_add_peer(server)
	for i in 3:
		var client := WebSocketMultiplayerPeer.new()
		if client.create_client("ws://127.0.0.1:%d" % port) != OK:
			return false
		_add_peer(client)
	for tick in 180:
		await physics_frame
		_poll(tick, 1)
		if _apis.all(func(api: SceneMultiplayer) -> bool: return api.get_peers().size() == 3):
			return true
	return false


func _add_peer(peer: MultiplayerPeer) -> void:
	var world := Node2D.new()
	world.name = "MotionPeer%d" % _worlds.size()
	root.add_child(world)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, world.get_path())
	api.multiplayer_peer = peer
	_worlds.append(world)
	_apis.append(api)


func _make_fixture() -> void:
	var owner := str(_apis[1].get_unique_id())
	for world in _worlds:
		var player := PLAYER.instantiate() as CharacterBody2D
		player.name = owner
		player.collision_layer = 0
		player.collision_mask = 0
		player.position = Vector2(-SEED, SEED)
		world.add_child(player)
		_players.append(player)
		for i in SYNC_SCENES.size():
			var actor := Node2D.new()
			actor.name = "Fixture%d" % i
			if world == _worlds[0]:
				actor.position = Vector2(SEED, i)
			var scene: Node = SYNC_SCENES[i].instantiate()
			var production := scene.get_node("MultiplayerSynchronizer") as MultiplayerSynchronizer
			var sync := MultiplayerSynchronizer.new()
			sync.name = "MultiplayerSynchronizer"
			sync.replication_interval = production.replication_interval
			var config := SceneReplicationConfig.new()
			for property in production.replication_config.get_properties():
				if (
					production.replication_config.property_get_replication_mode(property)
					== SceneReplicationConfig.REPLICATION_MODE_ALWAYS
				):
					config.add_property(property)
					config.property_set_replication_mode(
						property, SceneReplicationConfig.REPLICATION_MODE_ALWAYS
					)
			sync.replication_config = config
			actor.add_child(sync)
			world.add_child(actor)
			scene.free()


func _ready_to_measure() -> bool:
	for observer in [2, 3]:
		if _players[observer].position.x != -SEED + 1:
			return false
		for i in SYNC_SCENES.size():
			if _worlds[observer].get_node("Fixture%d" % i).position.x != SEED:
				return false
	return true


func _poll(tick: int, slow_period: int) -> void:
	if tick < 0 and not _players.is_empty():
		_players[1].position.x = -SEED + 1
	_apis[1].poll()
	_apis[0].poll()
	_apis[2].poll()
	if posmod(tick, slow_period) == 0:
		_apis[3].poll()
