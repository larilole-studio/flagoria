## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Stage the castle ring and check an enemy soldier cannot walk in through the gate.

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const GATE_NAMES: Array[Vector2i] = [TileCatalog.PALISADE_GATE_H, TileCatalog.PALISADE_GATE_V]

var _map: TileMap
var _anchor: Vector2i


func run() -> void:
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	var placed: Dictionary = _map.structure_placement_at(_map.spawn_point + Vector2i.UP)
	if placed.get("name") != "castle":
		printerr("castle_ring_enemy: no starter castle")
		done(false)
		return
	_anchor = placed["anchor"]
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	var gate := _anchor + Vector2i(0, -6)
	if (
		not await _clear_trees()
		or not await _walk_to(_anchor + Vector2i(0, -5))
		or not _stage(gate)
	):
		done(false)
		return
	step("tap the staged north palisade into a gate")
	await tap_key(KEY_3)
	await click("CanvasLayer1/BuildingsButton")
	await click("CanvasLayer1/BuildPicker/WallButton")
	await tap_cell(gate)
	var opened := await wait_until(
		func() -> bool: return _map.get_cell_atlas_coords(1, gate) in GATE_NAMES, 2.0
	)
	if not opened:
		await snapshot("gate-missed")
		done(false)
		return
	var west := _anchor + Vector2i(-4, -1)
	if not await _walk_to(west):
		done(false)
		return
	await snapshot("building-side")
	done(await _enemy_stops(gate))


func _clear_trees() -> bool:
	for cell in [_anchor + Vector2i(5, -1), _anchor + Vector2i(4, -2)]:
		if _map.predicted_clear(cell):
			continue
		if not _map.has_tree(cell, true):
			printerr("castle_ring_enemy: blocked ", cell, " ", _map.predict_cell(cell))
			return false
		if not await _chop(cell):
			return false
	return true


func _chop(cell: Vector2i) -> bool:
	if not _map.has_tree(cell, true):
		return true
	if not await _walk_to(cell + Vector2i.UP):
		return false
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


func _stage(gate: Vector2i) -> bool:
	var cells: Array[Vector2i] = [_anchor + Vector2i(3, 1), _anchor + Vector2i(4, 1)]
	for x in range(3, -1, -1):
		cells.append(_anchor + Vector2i(x, 2))
	for y in range(1, -7, -1):
		cells.append(_anchor + Vector2i(5, y))
	for x in range(4, -6, -1):
		cells.append(_anchor + Vector2i(x, -6))
	for y in range(-5, -1):
		cells.append(_anchor + Vector2i(-5, y))
	if not _map.place_wall_cells(cells, 1) or not _map.has_wall(gate):
		printerr("castle_ring_enemy: ring did not place")
		return false
	return true


func _enemy_stops(gate: Vector2i) -> bool:
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	var start := _map.to_global(_map.map_to_local(gate + Vector2i.UP))
	var soldier := requests.spawn_saved(
		{"name": "ring_rival", "owner": 2, "order": "hold", "pos": start, "seed": 11}
	)
	if soldier == null:
		return false
	step("an enemy soldier tries the gate")
	soldier.move_to(_map.to_global(_map.map_to_local(gate + Vector2i(0, 3))))
	var gate_y := _map.map_to_local(gate).y
	var struck := await wait_until(func() -> bool: return _map.wall_hp(gate) == 2, 4.0)
	var blocked: bool = struck and soldier.global_position.y < gate_y
	await snapshot("enemy-blocked" if blocked else "enemy-entered")
	return blocked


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


func _walk_to(cell: Vector2i) -> bool:
	var feet := hero().get_node("CollisionShape2D") as CollisionShape2D
	var here := _map.local_to_map(_map.to_local(feet.global_position))
	if here == cell:
		return true
	var path := _route(here, cell)
	if path.is_empty():
		printerr("castle_ring_enemy: no path ", here, " -> ", cell)
		return false
	for step_cell in path:
		if not await Walk.walk(self, _map, hero(), step_cell):
			return false
	return true
