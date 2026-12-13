## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const WALL_ACTION := "CanvasLayer1/WallPrompt/Actions/WallAction"
const TRAIN := "CanvasLayer1/BarracksTrain/Rows/TrainButton"

var _map: TileMap
var _interaction: Interaction
var _placer: ConstructionPlacer
var _owner: int
var _run_cells: Array[Vector2i] = []


func host_from_menu() -> void:
	await click(WORLDS_BUTTON)
	await _lower_mob_rate()
	await click(HOST_BUTTON)


func run() -> void:
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	_interaction = current_scene.get_node(INTERACTION)
	_placer = ConstructionPlacer.new(_map)
	_owner = get_multiplayer().get_unique_id()
	await grant_resources()
	print("CAST drive default camera zoom ", root.get_camera_2d().zoom)
	done(
		(
			await _walls_and_bastion()
			and await _enclosure(BuildCosts.GUARD_POST, BuildPlacement.Tool.GUARD)
			and await _enclosure(BuildCosts.BARRACKS, BuildPlacement.Tool.BARRACKS)
		)
	)


func _walls_and_bastion() -> bool:
	step("build a bastion and attach a straight palisade with a bend")
	var anchor := await _site(BuildCosts.TOWER)
	if anchor == Vector2i.MAX:
		return false
	if not await _build(BuildCosts.TOWER, BuildPlacement.Tool.TOWER, anchor):
		return false
	var gate := _run_cells[1]
	if not await _walk_to(gate + Vector2i.DOWN):
		return false
	await _tool(BuildPlacement.Tool.WALL)
	var origin := to_window(_map, _map.map_to_local(_interaction.build.cost_cell))
	var target := to_window(_map, _map.map_to_local(_run_cells[0]))
	await BuildDrag.drag_touch(self, origin, target)
	await click(WALL_ACTION)
	if not _map.has_wall(_run_cells[0]):
		printerr(
			"wall_ground_cast: starter refused at ", _run_cells[0], " ", _interaction.build.reasons
		)
		return false
	await click(WALL_ACTION)
	await _drag_by(_run_cells[2] - _run_cells[0])
	await _drag_by(_run_cells[3] - _run_cells[2])
	if not _run_cells.all(func(cell: Vector2i) -> bool: return _map.has_wall(cell)):
		printerr("wall_ground_cast: extension refused ", _interaction.build.reasons)
		return false
	await tap_key(KEY_1)
	await snapshot("wall-bastion-corner")
	return await _gate_round_trip(gate) and await _break_wall(gate)


func _gate_round_trip(gate: Vector2i) -> bool:
	step("make a gate and cross it, then restore the wall")
	await tap_key(KEY_3)
	await tap_cell(gate)
	if not _map.wall_state(gate).get("gate", false):
		printerr("wall_ground_cast: gate refused")
		return false
	await snapshot("gate")
	if not await Walk.walk(self, _map, hero(), gate):
		return false
	if not await Walk.walk(self, _map, hero(), gate + Vector2i.UP):
		return false
	await snapshot("gate-passage")
	await tap_cell(gate)
	if _map.wall_state(gate).get("gate", false):
		return false
	await snapshot("gate-restored")
	return true


func _break_wall(gate: Vector2i) -> bool:
	step("damage and break the palisade with the sword")
	await tap_key(KEY_1)
	var button: Node = current_scene.get_node("CanvasLayer1/TouchScreenButton")
	for hp in [2, 1, -1]:
		var press := root.get_final_transform() * Vector2(button.aim_center())
		var aim := _cell_window(gate) - to_window(hero(), Vector2.ZERO)
		await BuildDrag.drag_touch(self, press, press + aim.normalized() * 64.0)
		if not await wait_until(func() -> bool: return _map.wall_hp(gate) == hp, 2.0):
			printerr("wall_ground_cast: sword expected HP ", hp, " got ", _map.wall_hp(gate))
			return false
		if hp == 2:
			await snapshot("wall-damaged")
		await wait_until(func() -> bool: return not hero().isAttacking, 2.0)
		for i in 8:
			await physics_frame
	await snapshot("wall-removed")
	return true


func _enclosure(kind: StringName, tool: BuildPlacement.Tool) -> bool:
	step("build and enter " + kind)
	var gate := await _site(kind)
	if gate == Vector2i.MAX or not await _build(kind, tool, gate):
		return false
	await tap_key(KEY_1)
	if not await _walk_to(gate + Vector2i.DOWN):
		return false
	await snapshot(str(kind) + "-approach")
	if not await Walk.walk(self, _map, hero(), gate):
		return false
	if not await Walk.walk(self, _map, hero(), gate + Vector2i.UP):
		return false
	await snapshot(str(kind) + "-interior")
	if kind != BuildCosts.BARRACKS:
		return true
	return await _train() and await _view_barracks(gate)


func _view_barracks(gate: Vector2i) -> bool:
	step("step back for an unobstructed view of the barracks")
	if not await _walk_to(gate + Vector2i.DOWN * 4):
		return false
	var train := current_scene.get_node(TRAIN) as Button
	if not await wait_until(func() -> bool: return not train.is_visible_in_tree(), 2.0):
		return false
	await snapshot("barracks-clear-view")
	return true


func _train() -> bool:
	step("train a soldier at the barracks")
	var train := current_scene.get_node(TRAIN) as Button
	var soldiers := current_scene.get_node("World/Soldiers") as SoldierRequests
	if not await wait_until(
		func() -> bool: return train.is_visible_in_tree() and not train.disabled, 2.0
	):
		printerr("wall_ground_cast: Train unavailable")
		return false
	await click(TRAIN)
	if not await wait_until(func() -> bool: return soldiers.soldiers().size() == 1, 45.0):
		printerr("wall_ground_cast: training timed out")
		return false
	await snapshot("barracks-trained")
	return true


func _site(kind: StringName) -> Vector2i:
	var start := _feet_cell()
	for radius in range(3, 16):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var at := start + Vector2i(dx, dy)
				if not _placer.can_place_geometry(kind, [at]).is_empty():
					continue
				if kind == BuildCosts.TOWER:
					_run_cells = _wall_site(at)
					if _run_cells.is_empty():
						continue
				var stand := at + Vector2i(0, 2)
				if await _walk_to(stand):
					return at
	printerr("wall_ground_cast: no reachable site for ", kind)
	return Vector2i.MAX


func _wall_site(anchor: Vector2i) -> Array[Vector2i]:
	for side in [Vector2i.RIGHT, Vector2i.LEFT]:
		var first: Vector2i = anchor + side * 2 + Vector2i.UP
		var gate: Vector2i = first + side
		var tip: Vector2i = gate + side
		var run_cells: Array[Vector2i] = [first, gate, tip, tip + Vector2i.UP]
		if (
			run_cells.all(func(cell: Vector2i) -> bool: return _map.predicted_clear(cell))
			and _map.predicted_clear(gate + Vector2i.DOWN)
			and _map.predicted_clear(gate + Vector2i.UP)
		):
			return run_cells
	return []


func _build(kind: StringName, tool: BuildPlacement.Tool, anchor: Vector2i) -> bool:
	await _tool(tool)
	var initial := _interaction.build.cost_viewport
	var from := _map.local_to_map(_map.to_local(_interaction.to_world(initial)))
	await _drag_by(anchor - from)
	if (
		_map.structure_placement_at(anchor).get("name") == kind
		or (
			kind == BuildCosts.TOWER
			and DefenseStats.TYPES.has(_map.structure_placement_at(anchor).get("name"))
		)
	):
		return true
	printerr(
		"wall_ground_cast: placement refused for ",
		kind,
		" at ",
		anchor,
		" ",
		_interaction.build.reasons
	)
	return false


func _tool(tool: BuildPlacement.Tool) -> void:
	await tap_key(KEY_3)
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(tool)


func _drag_by(delta: Vector2i) -> void:
	var start := (
		root.get_final_transform() * (root.get_visible_rect().get_center() + Vector2(-60, -64))
	)
	await BuildDrag.drag_touch(
		self, start, start + _cell_window(delta) - _cell_window(Vector2i.ZERO)
	)


func _cell_window(cell: Vector2i) -> Vector2:
	return to_window(_map, _map.map_to_local(cell))


func _feet_cell() -> Vector2i:
	var feet := hero().get_node("CollisionShape2D") as CollisionShape2D
	return _map.local_to_map(_map.to_local(feet.global_position))


func _walk_to(finish: Vector2i) -> bool:
	var route := Walk.route(_map, _feet_cell(), finish, _owner)
	if route.is_empty():
		return false
	for cell in route.slice(1):
		if not await Walk.walk(self, _map, hero(), cell):
			return false
	return true
