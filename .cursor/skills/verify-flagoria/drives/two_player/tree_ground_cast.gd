## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const WorldMap := preload("res://Scripts/world/TileMap.gd")

const STAGES := ["live", "cut", "removed", "sprouted", "reloaded", "regrown"]
const PORT := 9786

var _exchange := OS.get_environment("TREE_CAST_PEER_EXCHANGE")
var _host := OS.get_environment("TREE_CAST_PEER_ROLE") == "host"
var _map: WorldMap
var _cells: Array[Vector2i] = []
var _world_center: Vector2


func run() -> void:
	if _exchange.is_empty():
		_fail("set TREE_CAST_PEER_EXCHANGE for the paired fixture")
		return
	if _host:
		if not await start_game() or not _listen_for_fixture_players(PORT):
			return
		root.get_node("DayNight").seek_phase("night")
		_write("listening", true)
	else:
		if not await _wait_for("listening") or not await _join_from_menu(PORT):
			return
	_map = current_scene.get_node(WORLD_MAP)
	_map.regrow_delay = 0.0
	if not await _agree_on_patch():
		return
	_world_center = _map.to_global(_map.map_to_local(_cells[0]))
	var camera := Camera2D.new()
	camera.zoom = root.get_camera_2d().zoom
	current_scene.add_child(camera)
	camera.global_position = _world_center
	camera.make_current()
	_map.generate_chunk(_map.to_local(_world_center))
	if not await _capture_night():
		return

	for phase: String in STAGES:
		if not await _capture_phase(phase):
			return
	done(true)


func _capture_night() -> bool:
	step("capture host and late joiner at night")
	var casts := _map.get_node("GroundShadows") as Node2D
	var clock := root.get_node("DayNight")
	var lights := clock.get_node("NightLights")
	if not await wait_until(
		func() -> bool:
			return (
				clock.synced
				and clock.phase() == "night"
				and casts.modulate.a == 0.25
				and lights.active_count() > 0
			),
		8.0
	):
		return _fail("night clock, tree opacity or lights did not settle")
	await snapshot("night-host" if _host else "night-joiner")
	if _host:
		if not await _wait_for("night-joiner"):
			return false
	else:
		_write("night-joiner", true)
	if _host:
		clock.seek_phase("day")
	if not await wait_until(
		func() -> bool: return clock.phase() == "day" and lights.active_count() == 0, 5.0
	):
		return _fail("the peers did not return to day")
	clock.set_process(false)
	return true


func _agree_on_patch() -> bool:
	if not _host:
		if not await _wait_for("cells"):
			return false
		_cells.assign(_read("cells"))
		return true
	if not await wait_until(func() -> bool: return root.multiplayer.get_peers().size() == 1, 20.0):
		return _fail("peer did not connect")
	var origin := _map.local_to_map(_map.to_local(hero().global_position))
	_map.generate_chunk(_map.to_local(hero().global_position))
	_cells = _select_cells(origin)
	if _cells.size() != 3:
		return _fail("no suitable woodland patch")
	_write("cells", _cells)
	return true


func _capture_phase(phase: String) -> bool:
	step(phase)
	if _host:
		if not _advance(phase):
			return _fail("host transition failed: " + phase)
		_write(phase, true)
	elif not await _wait_for(phase):
		return false
	if phase == "reloaded" and not _reload():
		return _fail("could not reload woodland save")
	if not await wait_until(_state_matches.bind(phase), 12.0):
		return _fail("world did not reach state " + phase)
	await process_frame
	await process_frame
	await snapshot(phase)
	if _host:
		return await _wait_for(phase + "-peer")
	_write(phase + "-peer", true)
	return true


func _select_cells(origin: Vector2i) -> Array[Vector2i]:
	var trees: Array[Vector2i] = []
	var sprout := Vector2i.MAX
	var sprouts := _map.tree_sprouts()
	var blocked := sprouts.blocked_cells()
	for y in range(-6, 7):
		for x in range(-6, 7):
			var cell := origin + Vector2i(x, y)
			if trees.size() < 2 and _map.has_tree(cell):
				trees.append(cell)
			elif sprout == Vector2i.MAX and sprouts.can_sprout(cell, blocked) != _map.NO_PLANT:
				sprout = cell
	if sprout != Vector2i.MAX:
		trees.append(sprout)
	return trees


func _advance(phase: String) -> bool:
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	match phase:
		"cut":
			return (
				interaction.host_cut(_cells[0]) != null and interaction.host_cut(_cells[1]) != null
			)
		"removed":
			if not _map.place_wall_cells([_cells[0]], 1):
				return false
			var requests: StructureRequests = current_scene.get_node("World/StructureRequests")
			requests.sync_to_peer(root.multiplayer.get_peers()[0])
		"sprouted":
			if not _map.tree_sprouts().add(_cells[2]):
				return false
			var sprouted: Array[Vector2i] = [_cells[2]]
			_map.trees_sprouted.emit(sprouted)
		"reloaded":
			var world := WorldSave.new(current_scene.world_params)
			world.object_changes = _map.object_changes()
			world.structures = StructureSaves.to_changes(_map)
			var saved := MapSave.save_world(world, "tree_cast_states")
			if saved["error"] != "":
				return false
			_write("save", ProjectSettings.globalize_path(saved["path"]))
		"regrown":
			_map.regrow_delay = 0.01
			_map.regrow_due()
			_map.regrow_delay = 0.0
	return true


func _reload() -> bool:
	var loaded := MapSave.load_world(str(_read("save")))
	var world: WorldSave = loaded.get("world")
	if world == null:
		return false
	_map.apply_map_params(world.params)
	_map.restore_object_changes(world.object_changes)
	StructureSaves.restore(world.structures, _map)
	_map.generate_chunk(_map.to_local(_world_center))
	return true


func _state_matches(phase: String) -> bool:
	var a := _cells[0]
	var b := _cells[1]
	var c := _cells[2]
	match phase:
		"live":
			return _map.has_tree(a) and _map.has_tree(b)
		"cut":
			return _stump(a) and _stump(b)
		"removed":
			return _map.has_wall(a) and not _stump(a) and _stump(b)
		"sprouted", "reloaded":
			return _map.has_wall(a) and not _stump(a) and _stump(b) and _map.has_tree(c)
		"regrown":
			return _map.has_tree(b) and not _stump(b) and _map.has_tree(c)
	return false


func _stump(cell: Vector2i) -> bool:
	return _map.get_cell_atlas_coords(_map.GROUND_DECOR_LAYER, cell) == TileCatalog.STUMP


func _wait_for(key: String) -> bool:
	if await wait_until(
		func() -> bool: return FileAccess.file_exists(_exchange.path_join(key)), 24.0
	):
		return true
	return _fail("timed out waiting for " + key)


func _read(key: String) -> Variant:
	return FileAccess.open(_exchange.path_join(key), FileAccess.READ).get_var()


func _write(key: String, value: Variant) -> void:
	var target := _exchange.path_join(key)
	var pending := target + ".pending"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	file.store_var(value)
	file.close()
	DirAccess.rename_absolute(pending, target)
