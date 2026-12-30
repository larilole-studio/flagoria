## fixture
extends "res://.cursor/skills/verify-flagoria/bin/production_pair.gd"
## launch: --seed 11
## The drive creates a repeatable mob roster and assigns it a raid target.
## Players build through the picker. Combat, movement and replication run live.

const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const WAVE_NAMES := [&"wave_slime", &"wave_crab"]
const SHOTS := ["approach", "arrows", "tower-damage", "kill", "cleared"]
const BASE_WALK := [
	"",
	"ui_right",
	"ui_right",
	"ui_up",
	"ui_left",
	"ui_up",
	"ui_left",
	"ui_up",
	"ui_up",
	"ui_right",
	"ui_right"
]

var _port: int
var _map: TileMap
var _guns: TowerGuns
var _health: BuildingHealth
var _mobs: MobSpawner
var _front: Vector2i
var _back: Vector2i
var _direction: Vector2i


func run() -> void:
	_port = int(OS.get_environment("FLAGORIA_WAVE_PORT"))
	if CLIENT in OS.get_cmdline_user_args():
		var role := OS.get_environment("FLAGORIA_WAVE_ROLE")
		var ok := await _join_from_menu(_port) and await _observe_wave(role)
		_finished = true
		quit(0 if ok else 1)
		return
	var socket := PacketPeerUDP.new()
	if socket.bind(0) != OK:
		_fail("wave defense: cannot reserve a local UDP port")
		return
	_port = socket.get_local_port()
	socket.close()
	OS.set_environment("FLAGORIA_WAVE_PORT", str(_port))
	if not await start_game():
		return
	_bind_scene()
	step("join the first observer before choosing tower sites")
	var client := await _connect_observer("client", "client-joined")
	if client < 0:
		_fail("wave defense: unable to launch the first client")
		return
	if not await _build_base():
		await _finish_observer(client)
		_fail("wave defense: unable to build both towers and clear the firing lane")
		return
	var host_framed := await _before_camera("host")
	if (
		not host_framed
		or not _publish_layout()
		or not await _wait_marker("client-ready", client, 45.0)
	):
		await _finish_observer(client)
		_fail("wave defense: unable to share the base location")
		return
	var ok := await _play_wave(client)
	await _finish_observer(client)
	done(ok)


func host_from_menu() -> void:
	var params: MapGenParams = root.get_node("MapGen").params
	params.set_island_size(MapGenParams.MEDIUM)
	var settings := root.get_node("GameSettings")
	settings.set_tower_range(48, false)
	settings.set_mob_rate(0.5, false)
	await super.host_from_menu()
	_listen_for_fixture_players(_port)


func _bind_scene() -> void:
	_map = current_scene.get_node(WORLD_MAP)
	_guns = current_scene.get_node("World/TowerGuns")
	_health = current_scene.get_node("World/BuildingHealth")
	_mobs = current_scene.get_node("World/Mobs")


func _build_base() -> bool:
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	step("find and build a front tower and a supporting tower")
	await grant_resources("AddWood")
	if interaction.mode != Interaction.Mode.INTERACT:
		await toggle_mode()
	for action in BASE_WALK:
		if action != "":
			await _walk(action)
		if _find_layout(interaction):
			break
	if _direction == Vector2i.ZERO:
		return false
	for anchor in [_front, _back]:
		await click(BUILDINGS)
		await _choose_building(BuildPlacement.Tool.TOWER)
		await _drag(_map, interaction, anchor)
		if not await wait_until(func() -> bool: return _tower_id(anchor) > 0, 3.0):
			printerr("wave defense: the picker did not place the tower at ", anchor)
			return false
	await tap_key(KEY_1)
	return await _leave_lane()


func _find_layout(interaction: Interaction) -> bool:
	var placer := ConstructionPlacer.new(_map)
	var tower := StructurePlacer.load_named(DefenseStats.WOOD)
	var director: RaidDirector = current_scene.get_node("World/RaidDirector")
	var candidates: Array[Vector2i] = _nearby_cells(_map, interaction).filter(
		_has_building_clearance.bind(tower)
	)
	for anchor in candidates:
		if not placer.can_place_geometry(BuildCosts.TOWER, [anchor]).is_empty():
			continue
		var flag := anchor + Vector2i.UP
		for direction in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			if not _open_lane(flag, direction):
				continue
			var existing := director.choose_target(flag + direction * 6)
			if existing.has("cell"):
				var offset: Vector2i = existing["cell"] - flag - direction * 6
				if maxi(absi(offset.x), absi(offset.y)) <= 6:
					continue
			var axis := Vector2i(direction.y, direction.x)
			for side in [axis, -axis]:
				var support: Vector2i = anchor + side * 4
				if (
					support in candidates
					and placer.can_place_geometry(BuildCosts.TOWER, [support]).is_empty()
				):
					_front = anchor
					_back = support
					_direction = direction
					return true
	return false


func _has_building_clearance(anchor: Vector2i, tower: Structure) -> bool:
	# Leave room for the castle elevation art beyond its footprint.
	var area := Rect2i(anchor - tower.anchor, tower.size).grow(2)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if _map.has_wall(cell) or not _map.structure_placement_at(cell).is_empty():
				return false
	return true


func _open_lane(flag: Vector2i, direction: Vector2i) -> bool:
	for distance in range(2, 7):
		var cell := flag + direction * distance
		if not _map.is_drawn(cell) or not _map.is_clear_ground(cell):
			return false
	return true


func _leave_lane() -> bool:
	var actor := hero() as CharacterBody2D
	var start := _map.local_to_map(_map.to_local(actor.global_position))
	var frontier: Array[Vector2i] = [start]
	var previous := {start: start}
	var goal := start
	while not frontier.is_empty() and previous.size() < 320:
		goal = frontier.pop_front()
		if _away_from_wave(_world_at(goal)):
			var path: Array[Vector2i] = []
			while goal != start:
				path.push_front(goal)
				goal = previous[goal]
			for cell in path:
				if not await WalkCells.walk(self, _map, actor, cell):
					return false
			return true
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP]:
			var next: Vector2i = goal + offset
			if not previous.has(next) and _map.is_drawn(next) and _map.is_clear_ground(next):
				previous[next] = goal
				frontier.append(next)
	return false


func _away_from_wave(point: Vector2) -> bool:
	var flag := _front + Vector2i.UP
	for distance in range(1, 7):
		if point.distance_to(_world_at(flag + _direction * distance)) < Mob.CHASE_RADIUS + 12.0:
			return false
	return point.distance_to(_world_at(_back + Vector2i.UP)) > 58.0


func _publish_layout() -> bool:
	_frame_base()
	return _write_values("layout", [_front, _back, _direction]) and write_marker("layout-ready")


func _start_observer(role: String) -> int:
	OS.set_environment("FLAGORIA_WAVE_ROLE", role)
	var keys := ["XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"]
	var saved := {}
	for key in keys:
		saved[key] = OS.get_environment(key)
		var scratch: String = saved[key].path_join(role)
		DirAccess.make_dir_recursive_absolute(scratch)
		OS.set_environment(key, scratch)
	var pid := launch_joiner()
	for key in keys:
		OS.set_environment(key, saved[key])
	return pid


func _play_wave(client: int) -> bool:
	step("send the raid through the clear lane")
	if (
		not _send_wave()
		or not await _record_wave("host")
		or not await _wait_marker("client-cleared", client, 8.0)
	):
		return false
	if _read_values("client-health") != _tower_health():
		printerr("wave defense: client and host tower health differ after clearing the raid")
		return false
	if not _write_values("health", _tower_health()):
		return false
	step("late join sees both surviving towers and the cleared lane")
	var late := await _connect_observer("late", "late-confirmed")
	if late < 0:
		return false
	var checked := await _after_late_join("host")
	var released := write_marker("release")
	await _finish_observer(late)
	return checked and released


func _connect_observer(role: String, ready: String) -> int:
	for attempt in 2:
		var pid := _start_observer(role)
		if pid < 0:
			break
		if await _wait_marker(ready, pid, 45.0):
			return pid
		await _finish_observer(pid)
		step("retry %s observer after join attempt %d" % [role, attempt + 1])
	return -1


func done(ok: bool) -> void:
	if CLIENT in OS.get_cmdline_user_args():
		_finished = true
		quit(0 if ok else 1)
	else:
		super.done(ok)


func _finish_observer(pid: int) -> void:
	if not await wait_until(func() -> bool: return not OS.is_process_running(pid), 2.0):
		OS.kill(pid)


func _send_wave() -> bool:
	var settings := root.get_node("GameSettings")
	# The starting castles are also valid raid targets. Assign the fixture's
	# wave to the front tower so the run covers the new base.
	_mobs.set_physics_process(false)
	for ambient in _mobs.mobs():
		if ambient.mob_type != MobCatalog.TRADER:
			ambient.queue_free()
	var flag := _front + Vector2i.UP
	var origin := flag + _direction * 5
	settings.set_raids_enabled(true, false)
	for i in WAVE_NAMES.size():
		var at := _mobs.to_local(_world_at(origin + _direction * i))
		var mob := (
			_mobs.spawner.spawn(
				{
					"name": WAVE_NAMES[i],
					"type": [MobCatalog.SLIME, MobCatalog.CRAB][i],
					"pos": at,
					"seed": 11
				}
			)
			as Mob
		)
		if mob == null:
			return false
		mob.hp = 6
		mob.assign_raid(flag, _tower_id(_front))
	return true


func _observe_wave(role: String) -> bool:
	_bind_scene()
	if role == "client":
		if not write_marker("client-joined"):
			return false
		if not await wait_until(
			func() -> bool: return FileAccess.file_exists(marker("layout-ready")), 60.0
		):
			return false
	var layout := _read_values("layout")
	if layout.size() != 3:
		return false
	_front = layout[0]
	_back = layout[1]
	_direction = layout[2]
	if not await _walk_to_base():
		return false
	if role == "late":
		var late_framed := await _before_camera("late")
		return await _confirm_late_state() if late_framed else false
	return await _follow_wave()


func _walk_to_base() -> bool:
	for action in BASE_WALK:
		if _base_visible():
			return true
		if action != "":
			await _walk(action)
	return await wait_until(_base_visible, 5.0)


func _follow_wave() -> bool:
	if not await _before_camera("client") or not await _leave_lane():
		printerr("wave defense: client could not leave the firing lane")
		return false
	_frame_base()
	if (
		not write_marker("client-ready")
		or not await _record_wave("client")
		or not _write_values("client-health", _tower_health())
		or not write_marker("client-cleared")
	):
		return false
	if not await _after_late_join("client"):
		return false
	return await wait_until(func() -> bool: return FileAccess.file_exists(marker("release")), 110.0)


func _base_visible() -> bool:
	if _tower_health().min() <= 0:
		return false
	for cell in [_front, _back, _front + Vector2i.UP + _direction * 6]:
		if not _map.is_drawn(cell) or _map.get_cell_source_id(0, cell) == -1:
			return false
	return true


func _confirm_late_state() -> bool:
	_frame_base()
	if _tower_health() != _read_values("health") or _wave_count() != 0:
		return false
	await snapshot("late-cleared")
	if not write_marker("late-confirmed"):
		return false
	return await _after_late_join("late")


func _write_values(key: String, values: Array) -> bool:
	var file := FileAccess.open(marker(key), FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(values)
	file.close()
	return true


func _read_values(key: String) -> Array:
	var file := FileAccess.open(marker(key), FileAccess.READ)
	if file == null:
		return []
	var values: Array = file.get_var()
	file.close()
	return values


func _before_camera(_role: String) -> bool:
	return true


func _after_late_join(_role: String) -> bool:
	return true


func _frame_base() -> void:
	var camera := Camera2D.new()
	camera.position = _world_at(_front + _direction * 2).lerp(_world_at(_back), 0.32)
	camera.zoom = Vector2(1.15, 1.15)
	current_scene.add_child(camera)
	camera.make_current()


func _record_wave(role: String) -> bool:
	var stages := {}
	var received := false
	var started := Time.get_ticks_msec()
	var crack_hp := _health.max_hp(_tower_id(_front)) / 2.0
	while Time.get_ticks_msec() - started < 24000:
		var wave := _wave_count()
		received = received or wave == WAVE_NAMES.size()
		var hp := _tower_health()
		var moments := [
			received and _mob_in_state(Mob.State.WALK),
			received and _arrow_visible(),
			received and hp[0] > 0 and hp[0] <= crack_hp,
			received and _mob_in_state(Mob.State.DYING),
			received and wave == 0 and hp.min() > 0,
		]
		for i in moments.size():
			var label: String = SHOTS[i]
			if moments[i] and not stages.has(label):
				stages[label] = true
				step(role + " " + label)
				await snapshot(role + "-" + label)
		if stages.size() == SHOTS.size():
			return true
		await process_frame
	printerr(
		"wave defense: ",
		role,
		" saw ",
		stages.keys(),
		", tower HP ",
		_tower_health(),
		", raiders left ",
		_wave_count()
	)
	return false


func _arrow_visible() -> bool:
	for shot in _guns.arrows:
		var flag := _world_at(_front + Vector2i.UP)
		if shot.from.distance_to(flag) < 14 and shot.elapsed >= 0.08:
			return true
	return false


func _wave_count() -> int:
	var count := 0
	for mob_name in WAVE_NAMES:
		if _mobs.has_node(NodePath(mob_name)):
			count += 1
	return count


func _mob_in_state(state: Mob.State) -> bool:
	for mob_name in WAVE_NAMES:
		var mob := _mobs.get_node_or_null(NodePath(mob_name)) as Mob
		if mob != null and mob.state == state:
			return true
	return false


func _tower_health() -> Array[int]:
	return [_health.hp(_tower_id(_front)), _health.hp(_tower_id(_back))]


func _tower_id(anchor: Vector2i) -> int:
	var entry: Dictionary = _map.structure_placement_at(anchor)
	return entry.get("id", 0) if entry.get("name") == DefenseStats.WOOD else 0


func _world_at(cell: Vector2i) -> Vector2:
	return _map.to_global(_map.map_to_local(cell))


func _wait_marker(key: String, pid: int, timeout: float) -> bool:
	await wait_until(
		func() -> bool:
			return FileAccess.file_exists(marker(key)) or not OS.is_process_running(pid),
		timeout
	)
	if FileAccess.file_exists(marker(key)):
		return true
	printerr("wave defense: missing proof for ", key)
	return false


func snapshot_state() -> Dictionary:
	var state := super.snapshot_state()
	state["tower_hp"] = _tower_health()
	state["visible_tower_arrow"] = _arrow_visible()
	var raiders := {}
	for mob_name in WAVE_NAMES:
		var mob := _mobs.get_node_or_null(NodePath(mob_name)) as Mob
		if mob != null:
			raiders[mob_name] = {"hp": mob.hp, "state": Mob.State.keys()[mob.state]}
	state["raiders"] = raiders
	return state
