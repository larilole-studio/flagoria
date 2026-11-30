## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Build a palisade ring around the starting castle, leave through its gate and
## through a free building side, and show an enemy soldier stopped outside.

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const PICKER := "CanvasLayer1/BuildPicker/"
const GATE_NAMES: Array[Vector2i] = [TileCatalog.PALISADE_GATE_H, TileCatalog.PALISADE_GATE_V]

var _map: TileMap
var _interaction: Interaction
var _anchor: Vector2i


func host_from_menu() -> void:
	await click(WORLDS_BUTTON)
	var rate: HSlider = current_scene.get_node(
		WORLDS_VIEW + "/Body/GameplayScroll/Rows/MobRateRow/MobRate"
	)
	var at := to_window(rate, Vector2(1.0, rate.size.y * 0.5))
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
		await process_frame
	await click(HOST_BUTTON)


func run() -> void:
	if not await start_game():
		return
	done(await _ring())


func _ring() -> bool:
	_map = current_scene.get_node(WORLD_MAP)
	_interaction = current_scene.get_node(INTERACTION)
	var placed: Dictionary = _map.structure_placement_at(_map.spawn_point + Vector2i.UP)
	if placed.get("name") != "castle":
		printerr("castle_ring: no starter castle")
		return false
	_anchor = placed["anchor"]
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	await grant_resources()
	if not await _build_ring():
		return false
	var gate := _anchor + Vector2i(0, -6)
	if not await _exits(gate):
		return false
	return await _enemy_stops(gate)


func _build_ring() -> bool:
	if not await _clear_trees():
		return false
	if not await _ready_wall(_anchor + Vector2i(4, 1)) or not await _lay(_south_chain()):
		return false
	return await _ready_wall(_anchor + Vector2i(4, 0)) and await _lay(_around_chain())


func _exits(gate: Vector2i) -> bool:
	if not await _walk_to(_anchor + Vector2i(0, -5)):
		return false
	step("closed ring around the castle")
	await snapshot("walled-in")
	if not await _open_gate(gate) or not await _leave_through(gate):
		return false
	return await _building_side(gate)


func _south_chain() -> Array[Vector2i]:
	var cells: Array[Vector2i] = [_anchor + Vector2i(3, 1)]
	for x in range(3, -1, -1):
		cells.append(_anchor + Vector2i(x, 2))
	return cells


func _around_chain() -> Array[Vector2i]:
	var cells: Array[Vector2i] = [_anchor + Vector2i(4, 1), _anchor + Vector2i(5, 1)]
	for y in range(0, -7, -1):
		cells.append(_anchor + Vector2i(5, y))
	for x in range(4, -6, -1):
		cells.append(_anchor + Vector2i(x, -6))
	for y in range(-5, -1):
		cells.append(_anchor + Vector2i(-5, y))
	return cells


func _clear_trees() -> bool:
	for cell in [_anchor + Vector2i(5, -1), _anchor + Vector2i(4, -2)]:
		if _map.predicted_clear(cell):
			continue
		if not _map.has_tree(cell, true):
			printerr("castle_ring: blocked cell ", cell, " ", _map.predict_cell(cell))
			return false
		if not await _chop_tree(cell):
			return false
	return true


func _chop_tree(cell: Vector2i) -> bool:
	if not _map.has_tree(cell, true):
		return true
	if not await _walk_to(cell + Vector2i.UP):
		return false
	step("clear the tree on the east run")
	await tap_key(KEY_3)
	var attack: Node = current_scene.get_node("CanvasLayer1/TouchScreenButton")
	for _swing in 4:
		if not _map.has_tree(cell, true):
			return true
		var press := root.get_final_transform() * Vector2(attack.aim_center())
		var aim := to_window(_map, _map.map_to_local(cell)) - to_window(hero(), Vector2.ZERO)
		await BuildDrag.drag_touch(self, press, press + aim + aim.normalized() * 8.0)
		await wait_until(func() -> bool: return not _map.has_tree(cell, true), 2.0)
	return not _map.has_tree(cell, true)


func _ready_wall(stand: Vector2i) -> bool:
	if not await _walk_to(stand):
		return false
	if not await wait_until(func() -> bool: return _view_cell() == stand, 1.0):
		printerr("castle_ring: camera at ", _view_cell(), " want ", stand)
		return false
	await tap_key(KEY_1)
	await tap_key(KEY_3)
	await click("CanvasLayer1/BuildingsButton")
	await click(PICKER + "WallButton")
	return _interaction.build.tool == BuildPlacement.Tool.WALL


func _lay(cells: Array[Vector2i]) -> bool:
	var tip := Vector2i.ZERO
	var started := false
	for cell in cells:
		if started and not await _near(cell):
			return false
		if started:
			await _drag_delta(tip, cell)
		else:
			await _drag_from_center(cell)
			started = true
		if not _map.has_wall(cell):
			printerr(
				"castle_ring: wall missing at ",
				cell,
				" preview ",
				_interaction.build.cells,
				" ",
				_interaction.build.reasons,
			)
			return false
		tip = cell
	return true


func _near(cell: Vector2i) -> bool:
	var here := _feet_cell()
	if here != cell and _inside(here) and _interaction.in_reach(cell):
		return true
	for side in _inward(cell):
		var stand: Vector2i = cell + side
		if not _inside(stand) or not _standable(stand):
			continue
		if stand == here or not _route(here, stand).is_empty():
			return stand == here or await _walk_to(stand)
	printerr("castle_ring: no stand beside ", cell, " from ", here)
	return false


func _inside(cell: Vector2i) -> bool:
	var rel := cell - _anchor
	return rel.x >= -4 and rel.x <= 4 and rel.y >= -5 and rel.y <= 1


func _inward(cell: Vector2i) -> Array[Vector2i]:
	var rel := cell - _anchor
	var sides: Array[Vector2i] = []
	if rel.x >= 5:
		sides.append(Vector2i.LEFT)
	elif rel.x <= -5:
		sides.append(Vector2i.RIGHT)
	if rel.y <= -6:
		sides.append(Vector2i.DOWN)
	elif rel.y >= 2:
		sides.append(Vector2i.UP)
	if sides.is_empty():
		sides = [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]
	return sides


func _standable(cell: Vector2i) -> bool:
	return _map.predicted_clear(cell) and not _map.has_wall(cell)


func _view_cell() -> Vector2i:
	var center := _interaction.get_viewport_rect().get_center()
	return _map.local_to_map(_map.to_local(_interaction.to_world(center)))


func _drag_from_center(cell: Vector2i) -> void:
	var center := root.get_visible_rect().get_center()
	var origin := _map.local_to_map(_map.to_local(_interaction.to_world(center)))
	var finger := root.get_final_transform() * (center + Vector2(-60, -64))
	var delta := _window_delta(origin, cell)
	await BuildDrag.drag_touch(self, finger, finger + delta)


func _drag_delta(from_cell: Vector2i, to_cell: Vector2i) -> void:
	var delta := _window_delta(from_cell, to_cell)
	await BuildDrag.drag_touch(self, Vector2(8, 8), Vector2(8, 8) + delta)


func _window_delta(from_cell: Vector2i, to_cell: Vector2i) -> Vector2:
	return (
		to_window(_map, _map.map_to_local(to_cell)) - to_window(_map, _map.map_to_local(from_cell))
	)


func _open_gate(gate: Vector2i) -> bool:
	step("tap the north palisade into a gate")
	await tap_cell(gate)
	var opened := await wait_until(
		func() -> bool: return _map.get_cell_atlas_coords(1, gate) in GATE_NAMES, 2.0
	)
	await snapshot("gate" if opened else "gate-missed")
	return opened


func _leave_through(gate: Vector2i) -> bool:
	step("walk out through the gate")
	var outside := gate + Vector2i.UP
	var left := (
		await Walk.walk(self, _map, hero(), gate) and await Walk.walk(self, _map, hero(), outside)
	)
	await snapshot("outside-gate" if left else "still-inside")
	return left


func _building_side(gate: Vector2i) -> bool:
	step("walk back in and out through the castle's west side")
	var inside := gate + Vector2i.DOWN
	if (
		not await Walk.walk(self, _map, hero(), gate)
		or not await Walk.walk(self, _map, hero(), inside)
	):
		return false
	var west := _anchor + Vector2i(-4, -1)
	if not await _walk_to(west):
		return false
	await snapshot("building-side")
	return _feet_cell() == west


func _enemy_stops(gate: Vector2i) -> bool:
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	var start := _map.to_global(_map.map_to_local(gate + Vector2i.UP))
	var soldier := requests.spawn_saved(
		{"name": "ring_rival", "owner": 2, "order": "hold", "pos": start, "seed": 11}
	)
	if soldier == null:
		return false
	step("an enemy soldier tries the gate")
	var goal := _map.to_global(_map.map_to_local(gate + Vector2i(0, 3)))
	soldier.move_to(goal)
	var gate_y := _map.map_to_local(gate).y
	var struck := await wait_until(func() -> bool: return _map.wall_hp(gate) == 2, 4.0)
	var blocked: bool = struck and soldier.global_position.y < gate_y
	await snapshot("enemy-blocked" if blocked else "enemy-entered")
	return blocked


func _walk_to(cell: Vector2i) -> bool:
	var here := _feet_cell()
	if here == cell:
		return true
	var path := _route(here, cell)
	if path.is_empty():
		printerr("castle_ring: no path ", here, " -> ", cell)
		return false
	for step_cell in path:
		if not await Walk.walk(self, _map, hero(), step_cell):
			return false
	return true


func _route(start: Vector2i, finish: Vector2i) -> Array[Vector2i]:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(start, Vector2i.ONE).expand(finish).grow(8)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in range(grid.region.position.y, grid.region.end.y):
		for x in range(grid.region.position.x, grid.region.end.x):
			var cell := Vector2i(x, y)
			if (
				_map.has_wall(cell)
				or (not _map.predicted_clear(cell) and not _map.is_hero_exit(cell, 1))
			):
				grid.set_point_solid(cell)
	grid.set_point_solid(start, false)
	return grid.get_id_path(start, finish)


func _feet_cell() -> Vector2i:
	var feet := hero().get_node("CollisionShape2D") as CollisionShape2D
	return _map.local_to_map(_map.to_local(feet.global_position))
