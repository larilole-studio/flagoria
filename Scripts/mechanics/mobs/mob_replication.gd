extends Timer

const REPLICATION_RADIUS := 896.0
const REPLICATION_UPDATE_SECONDS := 0.1

var _world: Node
var _syncs: Array[MultiplayerSynchronizer] = []


func _init(world: Node) -> void:
	_world = world
	process_callback = Timer.TIMER_PROCESS_PHYSICS
	wait_time = REPLICATION_UPDATE_SECONDS
	autostart = true
	timeout.connect(_refresh_visibility)


func track(actor: Node2D) -> void:
	if not multiplayer.is_server():
		return
	var filter := _actor_visible_to.bind(actor)
	for child in actor.get_children():
		var sync := child as MultiplayerSynchronizer
		if sync == null:
			continue
		sync.visibility_update_mode = MultiplayerSynchronizer.VISIBILITY_PROCESS_NONE
		sync.add_visibility_filter(filter)
		_syncs.append(sync)
		sync.tree_exited.connect(func() -> void: _syncs.erase(sync), CONNECT_ONE_SHOT)


func _actor_visible_to(peer_id: int, actor: Node2D) -> bool:
	if peer_id == 0:
		return false
	if peer_id == actor.get_multiplayer_authority():
		return true
	var hero := _world.get_node_or_null(str(peer_id)) as CharacterBody2D
	if hero == null:
		return false
	var offset := (actor.global_position - hero.global_position).abs()
	return maxf(offset.x, offset.y) <= REPLICATION_RADIUS


func _refresh_visibility() -> void:
	if _syncs.is_empty() or multiplayer.get_peers().is_empty():
		return
	for sync in _syncs:
		sync.update_visibility()
