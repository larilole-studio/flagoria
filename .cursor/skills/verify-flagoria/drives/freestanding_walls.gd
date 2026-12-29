## launch: --seed 8
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const WALL_ACTION := "CanvasLayer1/WallAction"

var _map: TileMap
var _interaction: Interaction


func host_from_menu() -> void:
	var params: MapGenParams = root.get_node("MapGen").params
	params.starter_wood = false
	await click(WORLDS_BUTTON)
	await _lower_mob_rate()
	await click(NEW_WORLD_BUTTON)


func run() -> void:
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	_interaction = current_scene.get_node(INTERACTION)
	var castle: Dictionary = _map.structure_placement_at(_map.spawn_point + Vector2i.UP)
	if castle.get("name") != "castle":
		_fail("freestanding_walls: starting castle missing")
		return
	done(await _build_perimeter(castle["anchor"], castle["id"]))


func _build_perimeter(anchor: Vector2i, id: int) -> bool:
	var cities: Cities = current_scene.get_node("World/Cities")
	var land: LandScore = current_scene.get_node("World/LandScore")
	var gate := anchor + Vector2i(0, 2)
	var corners: Array[Vector2i] = [
		anchor + Vector2i(-5, 2),
		anchor + Vector2i(-5, -6),
		anchor + Vector2i(5, -6),
		anchor + Vector2i(5, 2),
	]
	var ring: Array[Vector2i] = []
	for i in corners.size():
		var from := corners[i]
		var to := corners[(i + 1) % corners.size()]
		var offset := to - from
		for distance in int(offset.length()):
			ring.append(from + offset.sign() * distance)
	var baseline := land.covered_of(1)
	await grant_resources()
	if not await _lay_ring(ring, anchor):
		return false

	var courtyard := anchor + Vector2i.DOWN
	var enclosed := func() -> bool:
		var city: Dictionary = cities.cities.get(id, {})
		return (
			cities.owner_of(id) == 1
			and city.get("walls", {}).has(gate)
			and city.get("interior", {}).has(courtyard)
			and land.covered_of(1) > baseline
		)
	if not await wait_until(enclosed, 2.0):
		printerr("freestanding_walls: closed perimeter did not add courtyard and land score")
		return false
	await tap_key(KEY_1)
	await snapshot("closed-castle-city")

	step("turn the south wall into a gate and walk through")
	var inside := gate + Vector2i.UP
	if not await Walk.follow(self, _map, hero(), inside):
		return false
	await tap_key(KEY_3)
	await tap_cell(gate)
	if not await wait_until(func() -> bool: return _map.wall_state(gate).get("gate", false), 2.0):
		printerr("freestanding_walls: gate conversion failed")
		return false
	await tap_key(KEY_1)
	await snapshot("perimeter-gate")
	return (
		await Walk.walk(self, _map, hero(), gate)
		and await Walk.walk(self, _map, hero(), gate + Vector2i.DOWN)
		and enclosed.call()
	)


func _lay_ring(ring: Array[Vector2i], anchor: Vector2i) -> bool:
	step("place the first block away from the castle")
	var starter := ring[0]
	if not await _stand_inside(starter, anchor):
		return false
	await tap_key(KEY_3)
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.WALL)
	if not await _aim(_interaction.build.cost_cell, starter):
		return false
	await click(WALL_ACTION)
	if not _map.has_wall(starter):
		printerr("freestanding_walls: starter refused ", _interaction.build.reasons)
		return false
	await snapshot("freestanding-starter")
	await click(WALL_ACTION)
	var previous := starter
	step("extend around the castle and close the perimeter")
	for i in range(1, ring.size()):
		var cell := ring[i]
		if not await _stand_inside(cell, anchor) or not await _aim(previous, cell):
			return false
		if not _map.has_wall(cell):
			printerr(
				"freestanding_walls: segment refused at ", cell, " ", _interaction.build.reasons
			)
			return false
		previous = cell

	return true


func _stand_inside(cell: Vector2i, anchor: Vector2i) -> bool:
	var here := Walk.cell_at(_map, hero())
	var interior := Rect2i(anchor + Vector2i(-4, -5), Vector2i(9, 7))
	if (
		interior.has_point(here)
		and hero().global_position.distance_to(_interaction.cell_center(cell)) < 64.0
	):
		return true
	for side in WallSolver.STEPS:
		for turn in [Vector2i.ZERO, Vector2i(side.y, side.x), -Vector2i(side.y, side.x)]:
			var stand: Vector2i = cell + side + turn
			if not interior.has_point(stand) or not _map.predicted_clear(stand):
				continue
			if not Walk.route(_map, here, stand, 1).is_empty():
				return await Walk.follow(self, _map, hero(), stand) and _interaction.in_reach(cell)
	printerr("freestanding_walls: no courtyard approach to ", cell, " from ", here)
	return false


func _aim(from: Vector2i, to: Vector2i) -> bool:
	var delta := to_window(_map, _map.map_to_local(to)) - to_window(_map, _map.map_to_local(from))
	var visible := root.get_visible_rect()
	var stretch := root.get_final_transform()
	for fraction: Vector2 in [Vector2(0.35, 0.35), Vector2(0.5, 0.5), Vector2(0.65, 0.35)]:
		var point := visible.position + visible.size * fraction
		var start := stretch * point
		var end := stretch.affine_inverse() * (start + delta)
		if (
			not _interaction.touch_on_hud(point)
			and visible.has_point(end)
			and not _interaction.touch_on_hud(end)
		):
			await BuildDrag.drag_touch(
				self,
				start,
				start + delta,
				func() -> void:
					if _interaction.build.cells != [to] or _interaction.build.cell_ok != [true]:
						printerr(
							"freestanding_walls: preview ",
							_interaction.build.cells,
							" at ",
							to,
							" ",
							_interaction.build.reasons
						)
			)
			return true
	printerr("freestanding_walls: no playfield drag from ", from, " to ", to)
	return false
