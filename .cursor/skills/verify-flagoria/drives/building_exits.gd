## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const BUILDINGS := "CanvasLayer1/BuildingsButton"
const DIRECTIONS := [["ui_left", "ui_right"], ["ui_up", "ui_down"]]

var _map: TileMap
var _feet: CollisionShape2D
var _interaction: Interaction


func run() -> void:
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	_feet = hero().get_node("CollisionShape2D")
	_interaction = current_scene.get_node(INTERACTION)
	var home: Vector2i = _map.spawn_point
	var castle: Dictionary = _map.structure_placement_at(home + Vector2i.UP)
	if castle.get("name") != "castle":
		printerr("building_exits: no starter castle north of ", home)
		done(false)
		return
	var gate: Vector2i = castle["anchor"]
	if not await _check_castle(gate):
		done(false)
		return
	await grant_resources()
	if not await _wall_blocks_west(gate):
		done(false)
		return
	for building in [
		[BuildCosts.SAWMILL, "sawmill", BuildPlacement.Tool.SAWMILL, Vector2i.ZERO],
		[BuildCosts.MINE, "mine", BuildPlacement.Tool.MINE, Vector2i.ZERO],
		[BuildCosts.GUARD_POST, "guard_post", BuildPlacement.Tool.GUARD, Vector2i.UP],
		[BuildCosts.BARRACKS, "barracks", BuildPlacement.Tool.BARRACKS, Vector2i.UP],
		[BuildCosts.TOWER, "tower_wood", BuildPlacement.Tool.TOWER, Vector2i.UP],
	]:
		if not await _check_building(building):
			done(false)
			return
	done(true)


func host_from_menu() -> void:
	var params: MapGenParams = root.get_node("MapGen").params
	params.set_island_size(MapGenParams.MEDIUM)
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


func _check_castle(gate: Vector2i) -> bool:
	if not await _walk_to(gate + Vector2i.UP):
		printerr("building_exits: could not enter the starter gate")
		return false
	var sides := {
		"west": [gate + Vector2i(-2, -1), gate + Vector2i(-4, -1)],
		"north": [gate + Vector2i(-2, -3), gate + Vector2i(-2, -5)],
		"east": [gate + Vector2i(2, -1), gate + Vector2i(4, -1)],
		"south": [gate + Vector2i.UP, gate + Vector2i.DOWN],
	}
	for side: String in sides:
		step("walk through the castle's " + side + " side")
		var inside: Vector2i = sides[side][0]
		var outside: Vector2i = sides[side][1]
		if not await _walk_to(inside):
			printerr("building_exits: could not reach the inside of ", side)
			return false
		var exited := await _walk_to(outside)
		await snapshot("castle-" + side + ("-exit" if exited else "-blocked"))
		if not exited or not await _walk_to(inside):
			return false
		if not await _walk_to(Vector2i(inside.x, gate.y - 1)):
			return false
	return true


func _wall_blocks_west(gate: Vector2i) -> bool:
	var inside := gate + Vector2i(-2, -1)
	var outside := gate + Vector2i(-4, -1)
	step("place a palisade immediately outside the west exit")
	var stand := outside + Vector2i.UP
	if not _map.predicted_clear(stand) or not await _walk_to(inside):
		return false
	if not await _walk_to(outside) or not await _walk_to(stand):
		return false
	await tap_key(KEY_3)
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.WALL)
	await tap_cell(outside)
	await click("CanvasLayer1/WallPrompt/Actions/WallAction")
	if not _map.has_wall(outside):
		printerr("building_exits: could not place the west palisade at ", outside)
		return false
	await tap_key(KEY_1)
	var north := gate + Vector2i(-2, -5)
	if not await _walk_path(_ground_grid(stand).get_id_path(stand, north)):
		return false
	if not await _walk_to(inside):
		return false
	var blocked := not await _walk_to(outside)
	await snapshot("palisade-blocks-west-exit")
	return blocked and await _walk_to(inside) and await _walk_to(north)


func _check_building(building: Array) -> bool:
	var kind: StringName = building[0]
	var name: String = building[1]
	var inside: Vector2i = building[3]
	var structure := StructurePlacer.load_named(name)
	var exits := {
		"west": Vector2i(-structure.anchor.x - 1, inside.y),
		"east": Vector2i(structure.size.x - structure.anchor.x, inside.y),
		"north": Vector2i(0, -structure.anchor.y - 1),
		"south": Vector2i.DOWN,
	}
	var site := _find_site(kind, exits)
	if site.is_empty():
		printerr("building_exits: no reachable site for ", name)
		return false
	var anchor: Vector2i = site["anchor"]
	var entry: Vector2i = site["entry"]
	step("build " + name + " through the picker")
	if not await _walk_path(site["path"]):
		return false
	await click(BUILDINGS)
	await _choose_building(building[2])
	await _drag_to(anchor)
	if _map.structure_placement_at(anchor).get("name") != name:
		printerr("building_exits: placement did not reach ", name, " at ", anchor)
		return false
	await tap_key(KEY_1)
	if not await _walk_to(anchor + inside):
		return false

	return await _verify_sides(name, anchor, inside, exits) and await _walk_to(entry)


func _verify_sides(name: String, anchor: Vector2i, inside: Vector2i, exits: Dictionary) -> bool:
	for side: String in exits:
		var outside: Vector2i = anchor + exits[side]
		if name == "sawmill" and side == "south" and _map.has_tree(outside, true):
			await tap_key(KEY_3)
			var attack = current_scene.get_node("CanvasLayer1/TouchScreenButton")
			var press := root.get_final_transform() * Vector2(attack.aim_center())
			var aim := to_window(_map, _map.map_to_local(outside)) - to_window(hero(), Vector2.ZERO)
			await BuildDrag.drag_touch(self, press, press + aim + aim.normalized() * 8.0)
			if not await wait_until(func() -> bool: return not _map.has_tree(outside, true), 4.0):
				printerr("building_exits: could not clear the sawmill entrance tree")
				return false
		step("walk out of %s on the %s side" % [name, side])
		var ok := await _walk_to(outside)
		await snapshot("%s-%s-%s" % [name, side, "exit" if ok else "blocked"])
		if not ok or not await _walk_to(anchor + inside):
			return false
	return true


func _drag_to(cell: Vector2i) -> void:
	var center := root.get_visible_rect().get_center()
	var origin := _map.local_to_map(_map.to_local(_interaction.to_world(center)))
	var finger := root.get_final_transform() * (center + Vector2(-60, -64))
	var delta := (
		to_window(_map, _map.map_to_local(cell)) - to_window(_map, _map.map_to_local(origin))
	)
	await BuildDrag.drag_touch(self, finger, finger + delta)


func _find_site(kind: StringName, exits: Dictionary) -> Dictionary:
	var start := _map.local_to_map(_map.to_local(_feet.global_position))
	var grid := _ground_grid(start)
	var placer := ConstructionPlacer.new(_map)
	for radius in range(3, 16):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var anchor := start + Vector2i(x, y)
				if not placer.can_place_geometry(kind, [anchor]).is_empty():
					continue
				var available: Array[Vector2i] = []
				for offset: Vector2i in exits.values():
					var cell := anchor + offset
					if not grid.is_point_solid(cell):
						available.append(cell)
				var required := 3 if kind == BuildCosts.SAWMILL else 4
				if available.size() < required:
					continue
				for entry in available:
					var path := grid.get_id_path(start, entry)
					if not path.is_empty():
						return {"anchor": anchor, "entry": entry, "path": path}
	return {}


func _ground_grid(start: Vector2i) -> AStarGrid2D:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(start - Vector2i(18, 18), Vector2i(37, 37))
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in range(grid.region.position.y, grid.region.end.y):
		for x in range(grid.region.position.x, grid.region.end.x):
			var cell := Vector2i(x, y)
			if not _map.predicted_clear(cell):
				grid.set_point_solid(cell)
	return grid


func _walk_path(path: Array[Vector2i]) -> bool:
	if path.is_empty():
		return false
	for cell in path:
		if not await _walk_to(cell):
			return false
	return true


func _walk_to(cell: Vector2i) -> bool:
	var target := _map.to_global(_map.map_to_local(cell))
	var player := hero() as CharacterBody2D
	for axis in [0, 1]:
		for _frame in range(150):
			var offset: float = target[axis] - _feet.global_position[axis]
			var speed: float = player.velocity[axis]
			if absf(offset) < 1.5 and absf(speed) < 2.0:
				break
			var coast: float = speed * speed / (2.0 * player.FRICTION)
			var move := absf(offset) > maxf(0.7, coast) or offset * speed < 0.0
			Input.action_release(DIRECTIONS[axis][0])
			Input.action_release(DIRECTIONS[axis][1])
			if move:
				Input.action_press(DIRECTIONS[axis][int(offset > 0.0)])
			await physics_frame
		Input.action_release(DIRECTIONS[axis][0])
		Input.action_release(DIRECTIONS[axis][1])
		if absf(target[axis] - _feet.global_position[axis]) >= 2.0:
			print("building_exits: feet at ", _feet.global_position, " want ", target)
			return false
	return true
