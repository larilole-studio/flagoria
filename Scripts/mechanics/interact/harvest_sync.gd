class_name HarvestSync
extends RefCounted


class Harvest:
	var cell: Vector2i
	var plant: InteractableType
	var hits: int
	var elapsed := 0.0
	var impacts := 0
	var next_impact_at := ChopAction.IMPACT_AT
	var end_at: float
	var cancelled := false


const REMOTE_REPLY_TIMEOUT_MS := 10000

var pending_cell: Variant = null
var _i: Interaction
var _harvests: Dictionary[int, Harvest] = {}
var _deadline_ms := 0


func _init(interaction: Interaction) -> void:
	_i = interaction


func local_ready() -> bool:
	return (
		pending_cell == null
		and (
			_i.multiplayer.is_server()
			or (
				_i.multiplayer.multiplayer_peer.get_connection_status()
				== MultiplayerPeer.CONNECTION_CONNECTED
			)
		)
	)


func ask_host(cell: Vector2i) -> void:
	pending_cell = cell
	_deadline_ms = Time.get_ticks_msec() + REMOTE_REPLY_TIMEOUT_MS
	_i.request_cut.rpc_id(1, cell)


func tick(delta: float) -> void:
	if (
		pending_cell != null
		and (
			not Interaction.multiplayer_on(_i.multiplayer) or Time.get_ticks_msec() >= _deadline_ms
		)
	):
		_i.refuse_cut(pending_cell)
	if not _harvests.is_empty():
		_step_harvests(delta)


func request(peer: int, cell: Vector2i) -> void:
	if not _i.cut_limit.allow(peer):
		return
	var current := _harvests.get(peer) as Harvest
	if current != null and current.cell == cell:
		return
	var cutter := _harvest_actor(peer)
	if current != null or not _can_harvest(cutter, cell):
		_i.refuse_cut.rpc_id(peer, cell)
		return
	var plant: InteractableType = _i.world_map.tree_cuts.grown(cell)
	if plant == null and not _i.world_map.mineable_rock(cell):
		_i.refuse_cut.rpc_id(peer, cell)
		return
	var action := Harvest.new()
	action.cell = cell
	action.plant = plant
	action.hits = Tuning.chop_hits(plant) if plant else int(Tuning.value(&"hand_mining.rock_hits"))
	action.end_at = action.hits * ChopAction.CHOP_TIME
	_harvests[peer] = action
	_broadcast_harvest(peer, cell, facing(_i.cell_center(cell) - cutter.global_position))


func cancel(peer: int, cell: Vector2i) -> void:
	var action := _harvests.get(peer) as Harvest
	if action != null and action.cell == cell:
		_cancel_harvest(action)


func _cancel_harvest(action: Harvest) -> void:
	action.cancelled = true
	var end_of_swing := ceilf(action.elapsed / ChopAction.CHOP_TIME) * ChopAction.CHOP_TIME
	action.end_at = minf(
		action.end_at, maxf(end_of_swing, action.next_impact_at - ChopAction.IMPACT_AT)
	)


func _step_harvests(delta: float) -> void:
	for peer: int in _harvests.keys():
		var action := _harvests[peer]
		var actor := _harvest_actor(peer)
		if not action.cancelled:
			if not _can_harvest(actor, action.cell):
				_cancel_harvest(action)
			elif action.plant != null:
				if (
					action.impacts < action.hits
					and _i.world_map.tree_cuts.grown(action.cell) != action.plant
				):
					_cancel_harvest(action)
			elif not _i.world_map.mineable_rock(action.cell):
				_cancel_harvest(action)
		action.elapsed += minf(delta, ChopAction.CHOP_TIME)
		if not action.cancelled and action.impacts < action.hits:
			if action.plant != null:
				if action.elapsed >= ChopAction.fell_at(action.hits):
					action.impacts = action.hits
					var plant := _i.host_cut(action.cell)
					if plant != null:
						Inventory.issue_yields(_i, peer, action.cell, Tuning.chop_yields(plant))
			elif action.elapsed >= action.next_impact_at:
				action.impacts += 1
				action.end_at += action.elapsed - action.next_impact_at
				action.next_impact_at = action.elapsed + ChopAction.CHOP_TIME
				_i.world_map.resolve_mine_impact(action.cell, _i, actor, peer)
		if action.elapsed >= action.end_at:
			_harvests.erase(peer)
			_broadcast_harvest(peer, action.cell, "")


func _harvest_actor(peer: int) -> Node2D:
	return _i.get_node_or_null("../" + str(peer)) as Node2D


func _can_harvest(actor: Node2D, cell: Vector2i) -> bool:
	return (
		actor != null
		and not Interaction.player_dead(actor)
		and (
			actor.global_position.distance_to(_i.cell_center(cell))
			<= Interaction.CHOP_REACH + Interaction.REACH_SLACK
		)
	)


func show_host(cell: Vector2i, direction: String) -> void:
	if _i.multiplayer.is_server() and Interaction.multiplayer_on(_i.multiplayer):
		_broadcast_harvest(1, cell, direction)


func _broadcast_harvest(peer: int, cell: Vector2i, direction: String) -> void:
	_i.apply_harvest_pose(peer, cell, direction)
	if Interaction.multiplayer_on(_i.multiplayer):
		_i.apply_harvest_pose.rpc(peer, cell, direction)


func show_replica(peer: int, direction: String) -> void:
	var actor := _harvest_actor(peer)
	if actor != null and actor.has_method("set_remote_chop"):
		actor.set_remote_chop(direction)


static func facing(offset: Vector2) -> String:
	if absf(offset.x) > absf(offset.y):
		return "Left" if offset.x < 0.0 else "Right"
	return "Up" if offset.y < 0.0 else "Down"


static func pose_column(time: float) -> int:
	var within_swing := fmod(time, ChopAction.CHOP_TIME)
	var col := 0
	while (
		col < ChopAction.CHOP_FRAME_ENDS.size() - 1
		and within_swing >= ChopAction.CHOP_FRAME_ENDS[col]
	):
		col += 1
	return col
