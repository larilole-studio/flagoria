class_name StructureRequests
extends Node
## Host-request pipeline for structures (#497, #498, #278). A client asks; the
## host checks reach and the solo footprint, writes, charges the placer, and
## tells peers. Clients may request named structures and free-form walls.
## A joining peer's starting castle is placed by the host and published here.
## Clients still cannot write: can_place reports multiplayer on for a raw
## structure place.
signal wall_inspected(cell: Vector2i)
signal wall_placement_result(request_id: int, refusal: String)
const _WorldMap := preload("res://Scripts/world/TileMap.gd")

@export var map: _WorldMap
@export var interaction: Interaction
@export var inventory: Inventory
@export var cities: Cities
@export var world: Node2D

var _gate_finger := -1
var _gate_press := Vector2.ZERO
var _gate_cell := Vector2i.ZERO
var _last_gate_tap := Vector2i.MAX
var _repeat_gate_tap := false
var _inspect_wall := false
var _wall_publish_pending := false


func _process(_delta: float) -> void:
	if _wall_publish_pending:
		_publish()


func _unhandled_input(event: InputEvent) -> void:
	if not _gate_tool_active() or not is_instance_valid(interaction.player):
		_gate_finger = -1
		_last_gate_tap = Vector2i.MAX
		return
	if event is InputEventScreenDrag and event.index == _gate_finger:
		if event.position.distance_to(_gate_press) > Interaction.DRAG_START:
			_gate_finger = -1
	elif event is InputEventScreenTouch:
		_gate_touch(event)


func _gate_tool_active() -> bool:
	return (
		interaction != null
		and interaction.build.tool in [BuildPlacement.Tool.CUT, BuildPlacement.Tool.WALL]
	)


func targets_wall_gate(pos: Vector2) -> bool:
	return (
		_gate_tool_active()
		and is_instance_valid(interaction.player)
		and not interaction.touch_on_hud(pos)
		and _can_toggle_wall_gate(_gate_cell_at(pos))
	)


func _gate_cell_at(pos: Vector2) -> Vector2i:
	return map.local_to_map(map.to_local(interaction.to_world(pos)))


func _gate_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		var previous := _last_gate_tap
		_last_gate_tap = Vector2i.MAX
		var had_pointer := _gate_finger != -1
		_gate_finger = -1
		if had_pointer or interaction.touch_on_hud(event.position):
			return
		_inspect_wall = interaction.mode == Interaction.Mode.COMBAT and not event.double_tap
		wall_inspected.emit(Vector2i.MAX)
		if targets_wall_gate(event.position):
			_gate_finger = event.index
			_gate_press = event.position
			_gate_cell = _gate_cell_at(event.position)
			_repeat_gate_tap = event.double_tap and _gate_cell == previous
	elif event.index == _gate_finger:
		_gate_finger = -1
		if event.canceled or event.position.distance_to(_gate_press) > Interaction.DRAG_START:
			return
		if _gate_cell != _gate_cell_at(event.position):
			return
		if _inspect_wall:
			wall_inspected.emit(_gate_cell)
		elif _repeat_gate_tap or toggle_wall_gate(_gate_cell):
			if not _repeat_gate_tap:
				_last_gate_tap = _gate_cell
			interaction.build.clear_preview()
			interaction.cancel_build_touch()
			get_viewport().set_input_as_handled()


func _can_toggle_wall_gate(cell: Vector2i) -> bool:
	return (
		interaction.in_reach(cell)
		and not Interaction.player_dead(interaction.player)
		and map.wall_state(cell).get("owner") == multiplayer.get_unique_id()
	)


func toggle_wall_gate(cell: Vector2i) -> bool:
	if not _can_toggle_wall_gate(cell):
		return false
	var peer_id := multiplayer.get_unique_id()
	if multiplayer.is_server():
		return _host_toggle_wall_gate(cell, peer_id)
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	request_toggle_wall_gate.rpc_id(1, cell)
	return true


func _host_toggle_wall_gate(cell: Vector2i, peer_id: int) -> bool:
	var body := world.get_node_or_null(str(peer_id)) as Node2D
	if body == null or Interaction.player_dead(body):
		return false
	var reach := Interaction.REACH if peer_id == 1 else Interaction.REACH + Interaction.REACH_SLACK
	if body.global_position.distance_to(interaction.cell_center(cell)) > reach:
		return false
	if not map._walls.toggle_gate(cell, peer_id):
		return false
	if peer_id == multiplayer.get_unique_id():
		_publish()
	else:
		_wall_publish_pending = true
	return true


@rpc("any_peer", "reliable", "call_remote")
func request_toggle_wall_gate(cell: Vector2i) -> void:
	if ServerRequestBudget.allow_remote(world, ServerRequestBudget.Action.GATE):
		_host_toggle_wall_gate(cell, multiplayer.get_remote_sender_id())


func place(
	kind: StringName, cells: Array[Vector2i], quarter_turns: int = 0, request_id: int = 0
) -> bool:
	## Alone, ConstructionPlacer spends and writes. With peers, the host decides
	## and a client only sends the request. A connecting client sends nothing.
	if cells.is_empty():
		return false
	if (
		kind != BuildCosts.WALL_UPGRADE
		and multiplayer.is_server()
		and not Interaction.multiplayer_on(multiplayer)
	):
		if inventory == null:
			return false
		return ConstructionPlacer.new(map).place(kind, cells, inventory, quarter_turns)
	if (
		kind not in [BuildCosts.PLANK, BuildCosts.WALL_UPGRADE]
		and not BuildCosts.is_requestable(kind)
	):
		return false
	if multiplayer.is_server():
		return host_place(kind, cells, multiplayer.get_unique_id(), quarter_turns)
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return rpc_id(1, &"request_place", String(kind), cells, quarter_turns, request_id) == OK


func host_place(
	kind: StringName, cells: Array[Vector2i], peer_id: int, quarter_turns: int = 0
) -> bool:
	return _host_place(kind, cells, peer_id, quarter_turns).is_empty()


func _host_place(
	kind: StringName, cells: Array[Vector2i], peer_id: int, quarter_turns: int
) -> String:
	## Accept a request or return a refusal without charging the builder.
	if kind == BuildCosts.WALL_UPGRADE:
		return _host_upgrade_wall(cells, peer_id)
	if (
		not multiplayer.is_server()
		or inventory == null
		or (kind != BuildCosts.PLANK and not BuildCosts.is_requestable(kind))
		or cells.is_empty()
		or (BuildCosts.NAMED_STRUCTURES.has(kind) and cells.size() != 1)
	):
		return BuildCosts.NOT_PLACED
	var refusal := _placement_reach_refusal(
		peer_id, cells.slice(0, 1) if kind == BuildCosts.PLANK else cells
	)
	var placer := ConstructionPlacer.new(map)
	if refusal.is_empty():
		refusal = ", ".join(placer.prerequisite_refusals(kind, peer_id))
	if not refusal.is_empty():
		return refusal
	var local := peer_id == multiplayer.get_unique_id()
	var amount := placer.price(kind, cells)
	if not local:
		var why := BuildCosts.shortage(inventory.peer_balance(peer_id), amount)
		if not why.is_empty():
			return why
	var turns := FootprintOrientation.placement_turn(kind, quarter_turns)
	var payer := inventory if local else null
	var ends: Array[Vector2i] = []
	if kind == BuildCosts.PLANK:
		ends = placer.place_planks_for_peer(cells, payer)
	var placed := (
		not ends.is_empty()
		if kind == BuildCosts.PLANK
		else placer.place_for_peer(kind, cells, peer_id, payer, turns)
	)
	if not placed:
		var reasons := placer.can_place_geometry(kind, cells, turns)
		return (
			BuildCosts.NOT_PLACED if reasons.is_empty() else ", ".join(PackedStringArray(reasons))
		)
	if not local:
		interaction.issue_charge(peer_id, amount)
	if kind == BuildCosts.PLANK:
		if not multiplayer.get_peers().is_empty():
			interaction.apply_bridge.rpc(ends[0], ends[1])
	elif kind == BuildCosts.WALL_BLOCK:
		_publish()
	else:
		var anchor := cells[0]
		var placement := map.structure_placement_at(anchor)
		apply_structure.rpc(placement["name"], peer_id, anchor, turns, placement["id"], false)
		if cities != null and BuildCosts.CITY_KINDS.has(kind):
			cities.tick()
	return ""


func _placement_reach_refusal(peer_id: int, cells: Array[Vector2i]) -> String:
	var body := world.get_node_or_null(str(peer_id)) as Node2D
	if body == null or Interaction.player_dead(body):
		return "builder unavailable"
	for cell in cells:
		if (
			body.global_position.distance_to(interaction.cell_center(cell))
			> Interaction.REACH + Interaction.REACH_SLACK
		):
			return "out of reach"
	return ""


func demolish(cell: Vector2i) -> bool:
	if multiplayer.is_server():
		return _host_demolish(cell, multiplayer.get_unique_id()).is_empty()
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	request_demolish.rpc_id(1, cell)
	return true


func _host_demolish(cell: Vector2i, peer_id: int) -> String:
	var local := peer_id == multiplayer.get_unique_id()
	if not multiplayer.is_server() or (local and inventory == null):
		return BuildCosts.NOT_PLACED
	var body := world.get_node_or_null(str(peer_id)) as Node2D
	if body == null or Interaction.player_dead(body):
		return "builder unavailable"
	var reach := Interaction.REACH if local else Interaction.REACH + Interaction.REACH_SLACK
	if body.global_position.distance_to(interaction.cell_center(cell)) > reach:
		return "out of reach"
	var remover := ConstructionRemover.new(map)
	var why: String = remover.target_at(cell, peer_id)["reason"]
	if not why.is_empty():
		return why
	var target := remover.remove(cell, peer_id, inventory if local else null)
	if target.is_empty():
		return BuildCosts.NOT_PLACED
	var online := not multiplayer.get_peers().is_empty()
	match target["kind"]:
		BuildCosts.PLANK:
			if online:
				interaction.apply_bridge_removed.rpc(target["cells"])
		BuildCosts.WALL_BLOCK:
			_publish()
		_:
			publish_structure_removed(target["id"])
	if not local and target["refund"] != Vector2i.ZERO:
		if inventory != null:
			inventory.record_peer_credit(peer_id, target["refund"])
		receive_refund.rpc_id(peer_id, target["refund"])
	return ""


func publish_structure_removed(placement_id: int) -> void:
	if not multiplayer.is_server():
		return
	if not multiplayer.get_peers().is_empty():
		apply_structure_removed.rpc(placement_id)
	_publish()


@rpc("any_peer", "reliable", "call_remote")
func request_demolish(cell: Vector2i) -> void:
	if not ServerRequestBudget.allow_remote(world, ServerRequestBudget.Action.BUILD):
		return
	var peer := multiplayer.get_remote_sender_id()
	var refusal := _host_demolish(cell, peer)
	if not refusal.is_empty():
		receive_build_refusal.rpc_id(peer, &"demolish", cell, refusal)


@rpc("authority", "reliable", "call_remote")
func apply_structure_removed(placement_id: int) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		map.remove_structure(placement_id)


@rpc("authority", "reliable", "call_remote")
func receive_refund(amount: Vector2i) -> void:
	if multiplayer.get_remote_sender_id() == 1 and inventory != null:
		BuildCosts.credit(inventory, amount)


func _host_upgrade_wall(cells: Array[Vector2i], peer_id: int) -> String:
	if not multiplayer.is_server() or inventory == null or cells.size() != 1:
		return BuildCosts.NOT_PLACED
	var cell := cells[0]
	var reach_refusal := _placement_reach_refusal(peer_id, cells)
	if not reach_refusal.is_empty():
		return reach_refusal
	var local := peer_id == multiplayer.get_unique_id()
	var balance := BuildCosts.balance(inventory) if local else inventory.peer_balance(peer_id)
	var quote := BuildCosts.wall_run_quote(map, cell, peer_id)
	var price: Vector2i = quote["price"]
	var refusal := BuildCosts.wall_upgrade_refusal(map.wall_state(cell), peer_id, balance, price)
	if not refusal.is_empty():
		return refusal
	if local and not BuildCosts.charge(inventory, price):
		return BuildCosts.SPEND_FAILED
	if not WallBuilder.upgrade_run(map, quote["cells"]):
		if local:
			BuildCosts.credit(inventory, price)
		return BuildCosts.NOT_PLACED
	if not local:
		interaction.issue_charge(peer_id, price)
	_publish()
	return ""


func host_damage_wall(cell: Vector2i, amount := 1) -> bool:
	## Host applies one sword hit to a free-form wall (#35). At 0 hp the cell
	## is removed through host_erase_wall so cities stay in sync.
	if not multiplayer.is_server():
		return false
	var left := map.damage_wall_cell(cell, amount)
	if left < 0:
		return false
	WallImpact.show_hit(map, cell, amount, left)
	var hit := [cell, amount, left]
	if left == 0:
		return host_erase_wall(cell, hit)
	_publish(hit)
	return true


func host_erase_wall(cell: Vector2i, hit: Array = []) -> bool:
	## Host removes one free-form wall and sends the chain and the cities.
	## A loop that opens dissolves on the host; peers receive that list.
	if not multiplayer.is_server() or not map.erase_wall_cells([cell]):
		return false
	_publish(hit)
	return true


func publish_structure(structure_name: String, owner: int, anchor: Vector2i) -> void:
	## Host: a castle placed for a peer who just joined. Peers already in the
	## match receive it. The joining peer receives it in the map snapshot that
	## follows on the same channel; a repeat of this call is ignored.
	if not multiplayer.is_server():
		return
	if not multiplayer.get_peers().is_empty():
		var placement := map.structure_placement_at(anchor)
		apply_structure.rpc(structure_name, owner, anchor, 0, placement["id"], true)


func sync_to_peer(peer_id: int, send_walls := true) -> void:
	## Host: free-form walls and solved auto junction cells for a peer that
	## just joined. Cities are sent by Cities.sync_to_peer after this.
	if not multiplayer.is_server():
		return
	if _wall_publish_pending:
		_publish()
	if send_walls:
		apply_wall_state.rpc_id(peer_id, wall_snapshot(), [])
	# The placement list has already been sent on the same reliable channel.
	map.mine_production.sync_phases(peer_id)
	map.sawmill_production.sync_phases(peer_id)


func _publish(hit: Array = []) -> void:
	## Walls first, then Cities.tick, so a closed or opened loop is the host's
	## decision and leaves on the same reliable channel.
	_wall_publish_pending = false
	if not multiplayer.get_peers().is_empty():
		apply_wall_state.rpc(wall_snapshot(), hit)
	if cities != null:
		cities.tick()


func wall_snapshot() -> Array:
	## Wall state rows and solved auto junctions [cell, tile name].
	var autos: Array = []
	for cell: Vector2i in map.auto_structure_cells():
		var name := WallBuilder.atlas_wall_name(map.structure_object_at(cell))
		if name != "":
			autos.append([cell, name])
	return [map.free_wall_cells(true), autos]


@rpc("any_peer", "reliable", "call_remote")
func request_place(kind: String, cells: Array, quarter_turns: int = 0, request_id: int = 0) -> void:
	if not multiplayer.is_server() or kind.length() > 32:
		return
	var peer := multiplayer.get_remote_sender_id()
	var build_kind := StringName(kind)
	var refusal := BuildCosts.NOT_PLACED
	if ServerRequestBudget.allow_remote(world, ServerRequestBudget.Action.BUILD):
		var parsed := ConstructionPlacer.read_request_cells(build_kind, cells)
		if not parsed.is_empty() and (request_id == 0 or BuildCosts.is_requestable(build_kind)):
			refusal = _host_place(build_kind, parsed, peer, quarter_turns)
	elif not ServerRequestBudget.allow_reply(world, request_id != 0):
		return
	if request_id != 0 and build_kind == BuildCosts.WALL_BLOCK:
		_receive_wall_result.rpc_id(peer, request_id, refusal)
	elif not cells.is_empty() and cells[0] is Vector2i:
		if request_id != 0 and BuildCosts.NAMED_STRUCTURES.has(build_kind):
			_receive_footprint_result.rpc_id(peer, request_id, build_kind, cells[0], refusal)
		elif not refusal.is_empty():
			receive_build_refusal.rpc_id(peer, build_kind, cells[0], refusal)


@rpc("authority", "reliable", "call_remote")
func _receive_wall_result(request_id: int, refusal: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	wall_placement_result.emit(request_id, refusal)
	if interaction != null:
		interaction.build.wall.receive_wall_result(request_id, refusal)


@rpc("authority", "reliable", "call_remote")
func _receive_footprint_result(
	request_id: int, kind: StringName, cell: Vector2i, why: String
) -> void:
	if multiplayer.get_remote_sender_id() == 1 and request_id != 0 and interaction != null:
		interaction.build.receive_footprint_result(request_id, kind, cell, why)


@rpc("authority", "reliable", "call_remote")
func receive_build_refusal(kind: StringName, cell: Vector2i, reason: String) -> void:
	BuildPreview.show_refusal(interaction, kind, cell, reason)


@rpc("authority", "reliable", "call_remote")
func apply_structure(
	structure_name: String,
	owner: int,
	anchor: Vector2i,
	quarter_turns: int,
	placement_id: int,
	start_castle: bool
) -> void:
	## Preserve the host ID for city and capture state, including after removal.
	if multiplayer.get_remote_sender_id() != 1:
		return
	ConstructionPlacer.new(map).apply_replica(
		structure_name, anchor, owner, quarter_turns, placement_id, start_castle
	)


@rpc("authority", "reliable", "call_remote")
func _apply_production_phases(
	resource: StringName, phases: Dictionary, cadence: Dictionary
) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	match resource:
		Inventory.STONE:
			map.mine_production.apply_phases(phases, cadence)
		Inventory.WOOD:
			map.sawmill_production.apply_phases(phases, cadence)


@rpc("authority", "reliable", "call_remote")
func apply_wall_state(snapshot: Array, hit: Array) -> void:
	## Free-form chain, solved auto junctions and remaining hp the host decided.
	## A late joiner and a live place both use this, so the pieces match.
	if multiplayer.get_remote_sender_id() != 1:
		return
	if not hit.is_empty():
		WallImpact.show_hit(map, hit[0], hit[1], hit[2])
	install_wall_snapshot(snapshot)


func install_wall_snapshot(snapshot: Array) -> void:
	map.replace_wall_cells_from_host(snapshot[0])
	for entry in snapshot[1]:
		if (
			entry is Array
			and entry.size() >= 2
			and entry[0] is Vector2i
			and entry[1] is String
			and str(entry[1]) != ""
		):
			map.apply_solved_auto_junction(entry[0], str(entry[1]))
