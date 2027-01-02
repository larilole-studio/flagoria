## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const WALL_ACTION := "CanvasLayer1/WallAction"
const SIDES := [
	["west", Vector2i.LEFT, Vector2i(-3, -2)],
	["north", Vector2i.UP, Vector2i(0, -4)],
	["east", Vector2i.RIGHT, Vector2i(3, -2)],
	["south", Vector2i.DOWN, Vector2i(1, 0)],
]

var _map: TileMap
var _interaction: Interaction


func host_from_menu() -> void:
	await click(WORLDS_BUTTON)
	await _lower_mob_rate()
	await click(NEW_WORLD_BUTTON)


func run() -> void:
	root.size = Vector2i(960, 540)
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	_interaction = current_scene.get_node(INTERACTION)
	var castle: Dictionary = _map.structure_placement_at(_map.spawn_point + Vector2i.UP)
	if castle.get("name") != "castle":
		_fail("castle_wall_joins: starting castle not found")
		return
	await grant_resources()
	var anchor: Vector2i = castle["anchor"]
	for side in SIDES:
		step("build adjacent and separated wall ends on the castle's %s" % side[0])
		var path := _wall_path(anchor + side[2], side[1])
		if path.is_empty() or not await _build_path(path):
			_fail("castle_wall_joins: could not place the %s run %s" % [side[0], path])
			return
		await snapshot("castle-%s" % side[0])
	done(true)


func _wall_path(edge: Vector2i, outward: Vector2i) -> Array[Vector2i]:
	var tangent := Vector2i(-outward.y, outward.x)
	for shift: int in [0, 1, -1, 2, -2]:
		var start := edge + outward + tangent * shift
		for along: Vector2i in [tangent, -tangent]:
			var bend := start + outward
			var path: Array[Vector2i] = [start, bend, bend + along, bend + 2 * along]
			if (
				path.all(_clear_land)
				and _map.structure_placement_at(start - outward).get("name") == "castle"
				and _map.structure_placement_at(path.back() - 2 * outward).get("name") == "castle"
				and _clear_land(path.back() - outward)
				and not _map.is_hero_exit(start - outward, 1)
			):
				return path
	return []


func _clear_land(cell: Vector2i) -> bool:
	return (
		not _map.has_wall(cell)
		and _map.predicted_clear(cell)
		and WorldCellQueries.on_land(_map, cell)
	)


func _build_path(path: Array[Vector2i]) -> bool:
	if not await _stand_near(path[0], path):
		return false
	await tap_key(KEY_3)
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.WALL)
	var preview := _interaction.build.cells
	if preview.size() != 1 or not await _drag(preview[0], path[0]):
		return false
	await click(WALL_ACTION)
	if not _map.has_wall(path[0]):
		printerr("castle_wall_joins: starter refused at ", path[0], " ", _interaction.build.reasons)
		return false
	await click(WALL_ACTION)
	for i in range(1, path.size()):
		if not await _stand_near(path[i], path) or not await _drag(path[i - 1], path[i]):
			return false
		if not _map.has_wall(path[i]):
			printerr(
				"castle_wall_joins: extension refused at ", path[i], " ", _interaction.build.reasons
			)
			return false
	await tap_key(KEY_1)
	return true


func _stand_near(target: Vector2i, path: Array[Vector2i]) -> bool:
	var actor := hero() as CharacterBody2D
	var here := Walk.cell_at(_map, actor)
	if here not in path and _can_reach_wall(target):
		return true
	for distance: int in [1, 2]:
		for side in WallSolver.STEPS:
			var stand := target + side * distance
			if stand in path or not _clear_land(stand):
				continue
			if Walk.route(_map, here, stand, 1).is_empty():
				continue
			if await Walk.follow(self, _map, actor, stand) and _can_reach_wall(target):
				return true
			here = Walk.cell_at(_map, actor)
	printerr("castle_wall_joins: no stand in reach of ", target, " from ", here)
	return false


func _can_reach_wall(target: Vector2i) -> bool:
	return (
		_interaction.in_reach(target)
		and not _map.player_on_cell(target)
		and not _map.mob_on_cell(target)
	)


func _drag(from: Vector2i, to: Vector2i) -> bool:
	var delta := to_window(_map, _map.map_to_local(to)) - to_window(_map, _map.map_to_local(from))
	var visible := root.get_visible_rect()
	var stretch := root.get_final_transform()
	for y: float in [0.35, 0.5, 0.65]:
		for x: float in [0.35, 0.5, 0.65]:
			var point := visible.position + visible.size * Vector2(x, y)
			var start := stretch * point
			if (
				_interaction.touch_on_hud(point)
				or not visible.has_point(stretch.affine_inverse() * (start + delta))
			):
				continue
			await BuildDrag.drag_touch(self, start, start + delta)
			return true
	printerr("castle_wall_joins: no open drag from ", from, " to ", to)
	return false
