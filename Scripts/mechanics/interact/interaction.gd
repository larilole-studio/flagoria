class_name Interaction
extends Node2D
## Routes combat and interact input. The host decides terrain and construction changes.

signal mode_changed(mode: Mode)
## A chop's axe landed on `cell`; `hit` counts from 1 to the type's `hits`.
signal chop_hit(cell: Vector2i, hit: int)

enum Mode { COMBAT, INTERACT }


class Harvest:
	var cell: Vector2i
	var plant: InteractableType
	var hits: int
	var elapsed := 0.0
	var impacts := 0
	var next_impact_at := ChopAction.IMPACT_AT
	var end_at: float
	var cancelled := false


const REACH := 80.0  ## world px for building (planks, towers, walls)
const CHOP_REACH := 240.0  ## chop cone max; 8× sword reach 30, sword unchanged
const CHOP_ARC := PI * 0.75  ## same 135° sweep as AttackAim.ARC
## Extra world px the host allows a client's cut, as its copy of that
## player's position can lag a little behind.
const REACH_SLACK := 24.0
## Most cells in one apply_sprout_cells; a bigger pass goes in several.
const SPROUTS_PER_MESSAGE := 500
const DRAG_START := 6.0  ## viewport px a touch moves before it is a range, not a tap
const DEMOLISH_TAP_SLOP := 12.0  ## viewport px of finger movement allowed before canceling
## The invisible alternative tile a chop swaps in (kept in ChopAction).
const HIDDEN_ALT := ChopAction.HIDDEN_ALT
const INVENTORY_PATH := "../../Inventory"
const LINE_COLOR := Color(0.949, 0.918, 0.945, 0.9)
const FILL_COLOR := Color(0.949, 0.918, 0.945, 0.18)

var mode := Mode.COMBAT
var player: Node2D  ## the local player, set by bind()
var _touch: InputEventScreenTouch
var _start := Vector2.ZERO  ## viewport position where it went down
var _end := Vector2.ZERO
var _dragging := false
var _stick = preload("res://Scripts/mechanics/interact/chop_stick.gd").new()
## The chop, its effects and its sounds (Scripts/mechanics/trees/chop_action.gd).
var _chop := ChopAction.new(self)
var build := BuildPlacement.new()
## The chop's state, read through these (kept in ChopAction).
var chop_cell: Vector2i:
	get:
		return _chop.chop_cell
var chop_type: InteractableType:
	get:
		return _chop.chop_type
var chop_time: float:
	get:
		return _chop.chop_time
## The host's per-peer ceiling on request_cut (#355).
var cut_limit := CutRateLimit.new()
var _harvests: Dictionary[int, Harvest] = {}
var sfx_log: Array[AudioStream]:
	get:
		return _chop.sfx_log
var _puff: Sprite2D:
	get:
		return _chop._puff
var _hit: Sprite2D:
	get:
		return _chop._hit
var _fx: Sprite2D:
	get:
		return _chop._fx

@onready var world_map: TileMap = get_node("../worldMap")


func _ready() -> void:
	z_index = 3  # over the trees
	_chop.setup()
	build.setup(self)
	_chop.chop_hit.connect(chop_hit.emit)
	world_map.plants_regrown.connect(_on_plants_regrown)
	world_map.trees_sprouted.connect(_on_trees_sprouted)


func bind(local_player: Node2D) -> void:
	player = local_player


func set_mode(value: Mode) -> void:
	mode = value
	_cancel()
	build.on_mode_changed(mode)
	mode_changed.emit(mode)


func set_interact_enabled(enabled: bool) -> void:
	var next := Mode.INTERACT if enabled else Mode.COMBAT
	if next != mode:
		set_mode(next)


static func multiplayer_on(api: MultiplayerAPI) -> bool:
	## True for a client (connecting or connected) and for a host with at
	## least one peer connected; false offline or when hosting alone.
	var peer := api.multiplayer_peer
	if (
		peer == null
		or peer is OfflineMultiplayerPeer
		or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED
	):
		return false
	return not api.is_server() or not api.get_peers().is_empty()


func _process(delta: float) -> void:
	if not _harvests.is_empty():
		_step_harvests(delta)
	step_chop(delta)
	build.on_multiplayer_changed(multiplayer_on(multiplayer))
	if mode == Mode.INTERACT:
		if player != null and player_dead(player):
			if _touch != null or build.has_pointer_origin():
				_cancel()
		elif _touch != null or build.has_pointer_origin():
			_refresh_build_preview()
		queue_redraw()
	build.refresh_hud(_touch != null)


func _unhandled_input(event: InputEvent) -> void:
	_stick.handle_mouse_press(self, event)
	if mode != Mode.INTERACT or player == null or player_dead(player) or not build.tracks_pointer():
		return
	if event is InputEventScreenTouch:
		if event.pressed and _touch == null and not touch_on_hud(event.position):
			_touch = event
			_start = event.position
			_end = _start
			_refresh_build_preview()
		elif not event.pressed and _touch != null and event.index == _touch.index:
			_end = event.position
			if not event.canceled:
				_refresh_build_preview()
				if not build.targets_on_tap() or not _dragging:
					build.finish_pointer()
			_cancel()
			get_viewport().set_input_as_handled()


func _refresh_build_preview() -> void:
	if not build.targets_on_tap():
		var delta := _end - _start if _touch != null else Vector2.ZERO
		var mouse := _touch != null and _touch.device == InputEvent.DEVICE_ID_EMULATION
		build.preview_drag(delta, _end if mouse else Vector2.INF)
		return
	_dragging = _dragging or _start.distance_to(_end) > DEMOLISH_TAP_SLOP
	if _dragging:
		build.clear_preview()
	else:
		build.update_preview(_start, _start)


static func player_dead(node: Node) -> bool:
	var health := node.get_node_or_null("Health") as PlayerHealth
	return health != null and health.is_dead()


func touch_on_hud(pos: Vector2) -> bool:
	var zoom := player.get_node_or_null("Camera2D/MapZoom")
	return zoom != null and zoom.starts_on_hud(pos)


func cancel_build_touch() -> void:
	_touch = null
	_dragging = false


func _cancel() -> void:
	cancel_build_touch()
	_stick.cancel()
	build.clear_preview()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and _touch and event.index != _touch.index:
		_cancel()  # A second finger can start a pinch or press the HUD.
		if not touch_on_hud(event.position):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and _touch != null and event.index == _touch.index:
		_end = event.position
		_refresh_build_preview()
	_stick.handle(self, event)


func to_world(viewport_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * viewport_pos


func in_reach(cell: Vector2i) -> bool:
	return player != null and player.global_position.distance_to(cell_center(cell)) <= REACH


func chop_in_reach(cell: Vector2i) -> bool:
	return player != null and player.global_position.distance_to(cell_center(cell)) <= CHOP_REACH


func chop_sweep() -> Dictionary:
	## The attack-button drag as a chop cone. Empty until the finger has moved.
	if not _stick.dragging or player == null:
		return {}
	var delta := to_world(_stick.end) - to_world(_stick.start)
	if delta.length() <= 0.001:
		return {}
	return {"direction": delta.angle(), "reach": minf(delta.length(), CHOP_REACH)}


func cell_in_chop_sweep(cell: Vector2i, sweep: Dictionary) -> bool:
	if sweep.is_empty() or player == null:
		return false
	var offset := cell_center(cell) - player.global_position
	if offset.length() > float(sweep["reach"]) or offset.length() <= 0.001:
		return false
	return absf(angle_difference(float(sweep["direction"]), offset.angle())) <= CHOP_ARC * 0.5


func cell_center(cell: Vector2i) -> Vector2:
	return world_map.to_global(world_map.map_to_local(cell))


func choppables_in_rect(rect: Rect2) -> Array[Vector2i]:
	var half := Vector2(world_map.tile_set.tile_size) * world_map.global_scale / 2.0
	var grown := rect.grow_individual(half.x, half.y, half.x, half.y)
	var a := world_map.local_to_map(world_map.to_local(rect.position))
	var b := world_map.local_to_map(world_map.to_local(rect.end))
	var out: Array[Vector2i] = []
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var cell := Vector2i(x, y)
			if (
				world_map.choppable(cell)
				and grown.has_point(cell_center(cell))
				and chop_in_reach(cell)
			):
				out.append(cell)
	return out


func choppables_in_sweep() -> Array[Vector2i]:
	return _chop.targets_in_sweep()


func _release_drag() -> void:
	_pick_flowers_in_sweep()
	_chop.enqueue(choppables_in_sweep())


func _release_tap() -> void:
	## A short press on the attack button. Facing and full reach. `_end` is
	## not used: cut mode never writes it, and a build drag may have.
	var facing := _facing_angle()
	_pick_flowers_in_arc(facing, CHOP_REACH)
	_chop.enqueue(_chop.targets_toward(facing, CHOP_REACH))


func _facing_angle() -> float:
	var facing := "Down"
	if player != null and "lastAnimDirection" in player:
		facing = str(player.lastAnimDirection)
	match facing:
		"Up":
			return Vector2.UP.angle()
		"Left":
			return Vector2.LEFT.angle()
		"Right":
			return Vector2.RIGHT.angle()
		_:
			return Vector2.DOWN.angle()


func _pick_flowers_in_sweep() -> void:
	var sweep := chop_sweep()
	if sweep.is_empty():
		return
	_pick_flowers_in_arc(float(sweep["direction"]), float(sweep["reach"]))


func _pick_flowers_in_arc(direction: float, reach: float) -> void:
	if player == null or mode != Mode.INTERACT:
		return
	if multiplayer.is_server():
		_host_pick_flowers(player, direction, reach)
	elif multiplayer_on(multiplayer):
		request_pick_flowers.rpc_id(1, direction, reach)


func _host_pick_flowers(actor: Node2D, direction: float, reach: float) -> void:
	if actor == null or player_dead(actor):
		return
	var picked: Array[Vector2i] = world_map._object_removals.pick_flowers_in_arc(
		actor.global_position, direction, reach, CHOP_ARC
	)
	if not picked.is_empty() and multiplayer_on(multiplayer):
		apply_flower_picks.rpc(picked)


@rpc("any_peer", "reliable", "call_remote")
func request_pick_flowers(direction: float, reach: float) -> void:
	if (
		not multiplayer.is_server()
		or not is_finite(direction)
		or not (reach > 0 and reach <= CHOP_REACH)
	):
		return
	var peer := multiplayer.get_remote_sender_id()
	if cut_limit.allow(peer):
		_host_pick_flowers(get_node_or_null("../" + str(peer)) as Node2D, direction, reach)


@rpc("authority", "reliable", "call_remote")
func apply_flower_picks(cells: Array[Vector2i]) -> void:
	for cell in cells:
		world_map.pick_decor(cell)


func chopping() -> bool:
	return _chop.busy()


func sweep_cells() -> Array[Vector2i]:
	return _chop.sweep_cells()


func start_chop(cell: Vector2i) -> bool:
	return _chop.start_chop(cell)


func step_chop(delta: float) -> void:
	_chop.step_chop(delta, _stick.held(self, delta))


func _cut(cell: Vector2i) -> bool:
	## Cut the plant on `cell` for the local player. Alone it is cut here; a
	## host decides it with host_cut; a client asks the host and returns
	## false (the fall plays when receive_yields arrives, #350).
	if not multiplayer_on(multiplayer):
		var type: InteractableType = world_map.cut_choppable(cell)
		if type != null:
			receive_yields(cell, Tuning.chop_yields(type))
		return type != null
	if multiplayer.is_server():
		var cut := host_cut(cell)
		if cut != null:
			receive_yields(cell, Tuning.chop_yields(cut))
		return cut != null
	return false


func host_cut(cell: Vector2i) -> InteractableType:
	## Host: cut the plant the map grows on `cell`, drawn here or not, and
	## send the cut to every peer. Returns the type cut, or null when there
	## is none (never grown there, or cut already).
	var type: InteractableType = world_map.cut_grown(cell)
	if type != null:
		apply_cut.rpc(cell)
	return type


@rpc("any_peer", "reliable", "call_remote")
func request_cut(cell: Vector2i) -> void:
	## Host: alive and in reach cuts; otherwise refuse_cut (#350). A peer
	## over its CutRateLimit is dropped with no reply (#355).
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	if not cut_limit.allow(peer):
		return
	var current := _harvests.get(peer) as Harvest
	if current != null and current.cell == cell:
		return
	var cutter := _harvest_actor(peer)
	if current != null or not _can_harvest(cutter, cell):
		refuse_cut.rpc_id(peer, cell)
		return
	var plant: InteractableType = world_map.tree_cuts.grown(cell)
	if plant == null and not world_map.mineable_rock(cell):
		refuse_cut.rpc_id(peer, cell)
		return
	var action := Harvest.new()
	action.cell = cell
	action.plant = plant
	action.hits = Tuning.chop_hits(plant) if plant else int(Tuning.value(&"hand_mining.rock_hits"))
	action.end_at = action.hits * ChopAction.CHOP_TIME
	_harvests[peer] = action
	_broadcast_harvest(peer, cell, ChopAction.facing(cell_center(cell) - cutter.global_position))


@rpc("any_peer", "reliable", "call_remote")
func cancel_harvest(cell: Vector2i) -> void:
	if not multiplayer.is_server():
		return
	var action := _harvests.get(multiplayer.get_remote_sender_id()) as Harvest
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
					and world_map.tree_cuts.grown(action.cell) != action.plant
				):
					_cancel_harvest(action)
			elif not world_map.mineable_rock(action.cell):
				_cancel_harvest(action)
		action.elapsed += minf(delta, ChopAction.CHOP_TIME)
		if not action.cancelled and action.impacts < action.hits:
			if action.plant != null:
				if action.elapsed >= ChopAction.fell_at(action.hits):
					action.impacts = action.hits
					var plant := host_cut(action.cell)
					if plant != null:
						Inventory.issue_yields(self, peer, action.cell, Tuning.chop_yields(plant))
			elif action.elapsed >= action.next_impact_at:
				action.impacts += 1
				action.end_at += action.elapsed - action.next_impact_at
				action.next_impact_at = action.elapsed + ChopAction.CHOP_TIME
				world_map.resolve_mine_impact(action.cell, self, actor, peer)
		if action.elapsed >= action.end_at:
			_harvests.erase(peer)
			_broadcast_harvest(peer, action.cell, "")


func _harvest_actor(peer: int) -> Node2D:
	return get_node_or_null("../" + str(peer)) as Node2D


func _can_harvest(actor: Node2D, cell: Vector2i) -> bool:
	return (
		actor != null
		and not player_dead(actor)
		and actor.global_position.distance_to(cell_center(cell)) <= CHOP_REACH + REACH_SLACK
	)


func show_host_harvest(cell: Vector2i, direction: String) -> void:
	if multiplayer.is_server() and multiplayer_on(multiplayer):
		_broadcast_harvest(1, cell, direction)


func _broadcast_harvest(peer: int, cell: Vector2i, direction: String) -> void:
	apply_harvest_pose(peer, cell, direction)
	if multiplayer_on(multiplayer):
		apply_harvest_pose.rpc(peer, cell, direction)


@rpc("authority", "reliable", "call_remote")
func apply_harvest_pose(peer: int, cell: Vector2i, direction: String) -> void:
	if peer == multiplayer.get_unique_id():
		if direction.is_empty() and not multiplayer.is_server():
			_chop.finish_remote_chop(cell)
		return
	var actor := _harvest_actor(peer)
	if actor != null and actor.has_method("set_remote_chop"):
		actor.set_remote_chop(direction)


@rpc("authority", "reliable", "call_remote")
func apply_cut(cell: Vector2i) -> void:
	## A cut the host decided: show the stump here too, drawn or not.
	world_map.cut_grown(cell)


func _on_plants_regrown(cells: Array[Vector2i]) -> void:
	## Host: stumps regrew in one tick; regrow them on every peer too, in one
	## message.
	if multiplayer_on(multiplayer) and multiplayer.is_server():
		apply_regrow_cells.rpc(cells)


@rpc("authority", "reliable", "call_remote")
func apply_regrow_cells(cells: Array[Vector2i]) -> void:
	## Regrowths the host decided: the plants come back here at once. Applied
	## only when the host (peer 1) sent it, whatever the RPC mode above; a
	## cell with no cut here is left alone.
	if multiplayer.get_remote_sender_id() != 1:
		return
	for cell in cells:
		world_map.grow_back(cell)


func _on_trees_sprouted(cells: Array[Vector2i]) -> void:
	## Host: trees sprouted in one pass; sprout them on every peer too, at
	## most SPROUTS_PER_MESSAGE cells per message (like the join cut list, #354).
	if multiplayer_on(multiplayer) and multiplayer.is_server():
		for i in range(0, cells.size(), SPROUTS_PER_MESSAGE):
			apply_sprout_cells.rpc(cells.slice(i, i + SPROUTS_PER_MESSAGE))


@rpc("authority", "reliable", "call_remote")
func apply_sprout_cells(cells: Array[Vector2i]) -> void:
	## Sprouts the host decided, added here at once. Applied only when the
	## host (peer 1) sent it.
	if multiplayer.get_remote_sender_id() != 1:
		return
	for cell in cells:
		world_map.tree_sprouts().add(cell)


func place_planks(cells: Array[Vector2i]) -> bool:
	var requests := get_node("../StructureRequests") as StructureRequests
	return requests.place(BuildCosts.PLANK, cells)


func host_place_planks(cells: Array[Vector2i], peer_id: int) -> bool:
	var requests := get_node("../StructureRequests") as StructureRequests
	return requests.host_place(BuildCosts.PLANK, cells, peer_id)


@rpc("authority", "reliable", "call_remote")
func apply_bridge(from: Vector2i, to: Vector2i) -> void:
	world_map.build_bridge(from, to)


@rpc("authority", "reliable", "call_remote")
func apply_bridge_removed(cells: Array[Vector2i]) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		world_map.erase_bridge_cells(cells)


func issue_charge(peer_id: int, amount: Vector2i) -> void:
	var inventory := get_node_or_null(INVENTORY_PATH) as Inventory
	if multiplayer.is_server() and inventory != null:
		inventory.record_charge(peer_id, amount)
		receive_spending_balance.rpc_id(peer_id, inventory.peer_balance(peer_id))


@rpc("authority", "reliable", "call_remote")
func receive_spending_balance(balance: Vector2i) -> void:
	var inventory := get_node_or_null(INVENTORY_PATH) as Inventory
	if inventory != null:
		inventory.restore_balance(balance)


@rpc("authority", "reliable", "call_remote")
func refuse_cut(cell: Vector2i) -> void:
	## The host refused this client's cut of `cell`: no fall and no wood.
	_chop.refuse_cut(cell)


@rpc("authority", "reliable", "call_remote")
func receive_yields(cell: Vector2i, yields: Dictionary) -> void:
	## Add the named yields locally. This reply also confirms any pending cut (#350).
	var inventory := get_node_or_null(INVENTORY_PATH) as Inventory
	if inventory:
		for resource in yields:
			inventory.add(StringName(resource), int(yields[resource]))
	if multiplayer.get_remote_sender_id() == 1:
		_chop.confirm_cut(cell)


func _draw() -> void:
	if mode != Mode.INTERACT or player == null:
		return
	if build.tracks_pointer():
		build.draw_preview(self)
	elif _stick.dragging:
		var sweep := chop_sweep()
		if not sweep.is_empty():
			var origin := to_local(player.global_position)
			var points := ChopAction.cone_points(
				origin, float(sweep["direction"]), float(sweep["reach"])
			)
			draw_colored_polygon(points, FILL_COLOR)
			points.append(origin)
			draw_polyline(points, LINE_COLOR, 1.0)
