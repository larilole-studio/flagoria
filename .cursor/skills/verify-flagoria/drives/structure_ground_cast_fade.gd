## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const PORT := 9786
## Both players, both gatehouses and the tower.
const PEER_LIGHTS := 5
const LAYERS := ["GroundShadows"]
const PLOTS := [
	[DefenseStats.WOOD, Vector2i(-9, -3)],
	[DefenseStats.LEGACY_BALLISTA, Vector2i(7, -3)],
	["mine", Vector2i(-6, 4)],
	["sawmill", Vector2i(3, 4)],
]

var _exchange := OS.get_environment("STRUCTURE_CAST_PEER_EXCHANGE")
var _joining := OS.get_environment("STRUCTURE_CAST_PEER_ROLE") == "joiner"


func run() -> void:
	if _joining:
		done(await _join_settlement())
		return
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var center := map.local_to_map(map.to_local(hero().global_position))
	if not _settle(map, center):
		_fail("could not place settlement")
		return
	map.generate_chunk(map.map_to_local(center))
	_frame(map, center)
	if _exchange.is_empty():
		done(await _capture_phases(map))
		return
	if _listen_for_fixture_players(PORT):
		done(await _host_settlement(map, center))


func _settle(map: TileMap, center: Vector2i) -> bool:
	map.generate_chunk(map.map_to_local(center))
	var placements: Array = map.structures_for_sync(true)
	for plot: Array in PLOTS:
		placements.append([plot[0], 1, center + plot[1], 0])
	var wall: Array[Vector2i] = []
	for x in range(-9, 10):
		wall.append(center + Vector2i(x, 1))
	for y in range(-2, 1):
		wall.append(center + Vector2i(-9, y))
		wall.append(center + Vector2i(9, y))
	if map.replace_structures(placements) != placements.size():
		return false
	map.replace_wall_cells_from_host(wall)
	var birch := center + Vector2i(5, -2)
	map.set_cell(1, birch + Vector2i.UP, TileCatalog.SOURCE_ID, TileCatalog.TREE_BIRCH_TOP)
	map.set_cell(1, birch, TileCatalog.SOURCE_ID, TileCatalog.TREE_BIRCH_BOTTOM)
	GroundShadows.refresh_at(map, birch)
	return true


func _frame(map: TileMap, center: Vector2i) -> void:
	var camera := Camera2D.new()
	camera.zoom = Vector2.ONE
	current_scene.add_child(camera)
	camera.global_position = map.to_global(map.map_to_local(center))
	camera.make_current()


func _capture_phases(map: TileMap) -> bool:
	# Keep chunk refreshes from rebuilding geometry during the opacity holds.
	map.set_process(false)
	var clock := root.get_node("DayNight")
	clock.set_process(false)
	for phase: String in ["day", "dusk", "night", "dawn"]:
		step(phase)
		clock.seek_phase(phase)
		var opacity := 0.625
		if phase == "day":
			opacity = 1.0
		elif phase == "night":
			opacity = 0.25
		if not await wait_until(_view_matches.bind(map, phase, opacity), 5.0):
			return _fail("settlement opacities or lights did not settle at " + phase)
		await snapshot(phase)
		if phase in ["day", "night"] and not await _steady(map):
			return _fail("structure casts redrew during a steady hold")
	return true


func _view_matches(map: TileMap, phase: String, opacity: float, minimum_lights := 1) -> bool:
	var clock := root.get_node("DayNight")
	if not clock.synced or clock.phase() != phase:
		return false
	var lights := clock.get_node("NightLights")
	var light_count: int = lights.active_count()
	var lighting_ready := light_count == 0 if phase == "day" else light_count >= minimum_lights
	if not lighting_ready:
		return false
	for layer: String in LAYERS:
		var casts := map.get_node_or_null(layer) as Node2D
		if casts == null or casts.modulate.a != opacity:
			return false
	return true


func _steady(map: TileMap) -> bool:
	var draws := [0]
	var count := func() -> void: draws[0] += 1
	for layer: String in LAYERS:
		map.get_node(layer).draw.connect(count)
	await create_timer(0.55).timeout
	for layer: String in LAYERS:
		map.get_node(layer).draw.disconnect(count)
	return draws[0] == 0


func _host_settlement(map: TileMap, center: Vector2i) -> bool:
	root.get_node("DayNight").seek_phase("night")
	_write("settlement", center)
	step("wait for the late joiner at night")
	if not await wait_until(func() -> bool: return root.multiplayer.get_peers().size() == 1, 20.0):
		return _fail("no peer joined")
	if not await wait_until(_view_matches.bind(map, "night", 0.25, PEER_LIGHTS), 8.0):
		return _fail("host settlement did not reach night opacity")
	await snapshot("night-host")
	_write("night-host", true)
	return await wait_until(_exists.bind("night-joiner"), 25.0)


func _join_settlement() -> bool:
	if not await wait_until(_exists.bind("settlement"), 20.0) or not await _join_from_menu(PORT):
		return false
	var center: Vector2i = (
		FileAccess.open(_exchange.path_join("settlement"), FileAccess.READ).get_var()
	)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	map.generate_chunk(map.map_to_local(center))
	_frame(map, center)
	step("verify the synced settlement and night opacity")
	if not await wait_until(_peer_matches.bind(map, center), 12.0):
		return _fail("late joiner did not get the night settlement")
	await snapshot("night-joiner")
	_write("night-joiner", true)
	return await wait_until(_exists.bind("night-host"), 25.0)


func _peer_matches(map: TileMap, center: Vector2i) -> bool:
	for plot: Array in PLOTS:
		var placement: Dictionary = map.structure_placement_at(center + plot[1])
		if plot[0] == DefenseStats.LEGACY_BALLISTA:
			if (
				placement.get("name") != DefenseStats.WOOD
				or placement.get("upgrade_level") != DefenseStats.BALLISTA_LEVEL
			):
				return false
		elif placement.get("name") != plot[0]:
			return false
	var placements: Dictionary = map.placed_structures()
	var has_host_gatehouse := placements.values().any(
		func(plot: Dictionary) -> bool:
			return plot.get("name") == "castle" and plot.get("owner") == 1
	)
	return (
		has_host_gatehouse
		and map.has_wall(center + Vector2i(0, 1))
		and _view_matches(map, "night", 0.25, PEER_LIGHTS)
	)


func _exists(key: String) -> bool:
	return FileAccess.file_exists(_exchange.path_join(key))


func _write(key: String, value: Variant) -> void:
	var target := _exchange.path_join(key)
	var pending := target + ".pending"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	file.store_var(value)
	file.close()
	DirAccess.rename_absolute(pending, target)
