class_name Interaction
extends Node2D
## Combat or interact mode. Combat leaves the map to AttackAim.
## Interact Cut aims from the attack button (ChopStick): a drag past
## DRAG_START sets the cone's direction and its reach, clamped to CHOP_REACH,
## and a shorter press chops in the facing direction at full reach. Plants and rocks
## queue in the cone. Build gestures are tracked separately from chop.
## The host decides cuts, regrowth and sprouts. Named structure, wall and
## demolition requests go through StructureRequests.

signal mode_changed(mode: Mode)
## A chop's axe landed on `cell`; `hit` counts from 1 to the type's `hits`.
signal chop_hit(cell: Vector2i, hit: int)

enum Mode { COMBAT, INTERACT }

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
var _touch := -1  ## index of the touch being followed, or -1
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
	var wheel := get_node_or_null("/root/Flagoria/CanvasLayer1/ToolWheel")
	if wheel != null and wheel.has_method("follow_mode"):
		wheel.follow_mode(mode)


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
	step_chop(delta)
	var mp := multiplayer_on(multiplayer)
	build.on_multiplayer_changed(mp)
	if mode == Mode.INTERACT:
		if player != null and player_dead(player):
			if _touch != -1 or build.has_pointer_origin():
				_cancel()
		elif _touch != -1 or build.has_pointer_origin():
			_refresh_build_preview()
		queue_redraw()
	build.refresh_hud(_touch != -1)


func _unhandled_input(event: InputEvent) -> void:
	if mode != Mode.INTERACT or player == null or player_dead(player) or not build.tracks_pointer():
		return
	if event is InputEventScreenTouch:
		if event.pressed and _touch == -1 and not touch_on_hud(event.position):
			_touch = event.index
			_start = event.position
			_end = _start
			_refresh_build_preview()
		elif not event.pressed and event.index == _touch:
			_end = event.position
			if not event.canceled:
				_refresh_build_preview()
				if build.tool != BuildPlacement.Tool.DEMOLISH or not _dragging:
					build.finish_pointer()
			_cancel()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _touch:
		_end = event.position
		_refresh_build_preview()


func _refresh_build_preview() -> void:
	if build.tool != BuildPlacement.Tool.DEMOLISH:
		build.preview_drag(_end - _start if _touch != -1 else Vector2.ZERO, _end)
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
	_touch = -1
	_dragging = false


func _cancel() -> void:
	cancel_build_touch()
	_stick.cancel()
	build.clear_preview()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and _touch != -1 and event.index != _touch:
		_cancel()  # A second finger can start a pinch or press the HUD.
		if not touch_on_hud(event.position):
			get_viewport().set_input_as_handled()
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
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
	world_map._object_removals.pick_flowers_in_arc(
		player.global_position, direction, reach, CHOP_ARC
	)


func chopping() -> bool:
	return _chop.chopping()


func sweep_cells() -> Array[Vector2i]:
	return _chop.sweep_cells()


func start_chop(cell: Vector2i) -> bool:
	return _chop.start_chop(cell)


func step_chop(delta: float) -> void:
	_chop.step_chop(delta)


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
	if (
		world_map.choppable(cell) == null
		or (
			multiplayer.multiplayer_peer.get_connection_status()
			!= MultiplayerPeer.CONNECTION_CONNECTED
		)
	):
		return false
	_chop.ask_host(cell)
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
	var cutter := get_node_or_null("../" + str(peer)) as Node2D
	var near := (
		cutter != null
		and not player_dead(cutter)
		and cutter.global_position.distance_to(cell_center(cell)) <= CHOP_REACH + REACH_SLACK
	)
	var type: InteractableType = host_cut(cell) if near else null
	if type == null:
		refuse_cut.rpc_id(peer, cell)
		return
	receive_yields.rpc_id(peer, cell, Tuning.chop_yields(type))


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
	## Place a plank run for the local player. Alone it goes through
	## ConstructionPlacer.place; a host with peers spends then broadcasts
	## apply_bridge; a client asks the host and returns true when it asked
	## (the bridge and the wood charge come back).
	if cells.is_empty():
		return false
	if not multiplayer_on(multiplayer):
		return _place_planks_local(cells)
	if multiplayer.is_server():
		return host_place_planks(cells, multiplayer.get_unique_id())
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	request_place_planks.rpc_id(1, cells)
	return true


func _place_planks_local(cells: Array[Vector2i]) -> bool:
	var inventory := get_node_or_null(INVENTORY_PATH) as Inventory
	if inventory == null:
		return false
	return ConstructionPlacer.new(world_map).place(BuildCosts.PLANK, cells, inventory)


func host_place_planks(cells: Array[Vector2i], peer_id: int) -> bool:
	## Host: place and publish the plank run, then charge its builder.
	if (
		not multiplayer.is_server()
		or cells.is_empty()
		or cells.size() > ConstructionPlacer.MAX_PLANK_RUN
	):
		return false
	var placer_node := get_node_or_null("../" + str(peer_id)) as Node2D
	if placer_node == null or player_dead(placer_node):
		return false
	if placer_node.global_position.distance_to(cell_center(cells[0])) > REACH + REACH_SLACK:
		return false
	var placer := ConstructionPlacer.new(world_map)
	var local := peer_id == multiplayer.get_unique_id()
	var inventory := get_node_or_null(INVENTORY_PATH) as Inventory if local else null
	if local and inventory == null:
		return false
	if not placer.place_for_peer(BuildCosts.PLANK, cells, peer_id, inventory):
		return false
	if not local:
		issue_charge(peer_id, Vector2i(cells.size(), 0))
	var ends := placer.plank_ends(cells)
	apply_bridge.rpc(ends[0], ends[1])
	return true


@rpc("any_peer", "reliable", "call_remote")
func request_place_planks(cells: Array[Vector2i]) -> void:
	if not multiplayer.is_server():
		return
	host_place_planks(cells, multiplayer.get_remote_sender_id())


@rpc("authority", "reliable", "call_remote")
func apply_bridge(from: Vector2i, to: Vector2i) -> void:
	world_map.build_bridge(from, to)


@rpc("authority", "reliable", "call_remote")
func apply_bridge_removed(cells: Array[Vector2i]) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		world_map.erase_bridge_cells(cells)


func issue_charge(peer_id: int, amount: Vector2i) -> void:
	var inventory := get_node_or_null(INVENTORY_PATH) as Inventory
	if inventory != null:
		inventory.record_charge(peer_id, amount)
	receive_charge.rpc_id(peer_id, amount.x, amount.y)


@rpc("authority", "reliable", "call_remote")
func receive_charge(wood: int, stone: int = 0) -> void:
	var inventory := get_node_or_null(INVENTORY_PATH) as Inventory
	if inventory != null:
		var amount := Vector2i(wood, stone)
		BuildCosts.charge(inventory, amount)
		inventory.processed_charges += amount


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
