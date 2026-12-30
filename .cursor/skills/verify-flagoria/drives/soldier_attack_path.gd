## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49

const WorldMap := preload("res://Scripts/world/TileMap.gd")

const PEER_SOLDIER := "path_peer_soldier"
const STRUCTURE_SOLDIER := "path_structure_soldier"
const BARRACKS := "barracks"
const BARRACKS_OFFSET := Vector2i(3, 0)

var _port := 0


func host_from_menu() -> void:
	await super.host_from_menu()
	_listen_for_fixture_players(_port)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "--path-client":
		done(await _observe_on_client(int(args[1]), args[2]))
		return
	var socket := PacketPeerUDP.new()
	if socket.bind(0, "127.0.0.1") != OK:
		_fail("soldier attack path: no fixture port")
		return
	_port = socket.get_local_port()
	socket.close()
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.set_physics_process(false)
	mobs.clear_mobs()
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var player_pass := await _attack_player(map, origin)
	var structure_site := _site(map, origin, true)
	if structure_site == Vector2i.MAX:
		_fail("soldier attack path: no structure fixture site")
		return
	var structure_pass := await _attack_structure(map, structure_site)
	done(player_pass and structure_pass)


func _attack_player(map: TileMap, origin: Vector2i) -> bool:
	step("host soldier approaches a real peer behind a solid tree")
	var path := OS.get_environment("VERIFY_EVIDENCE_DIR").path_join("peer-fixture")
	var pid := _launch_client(path)
	if pid <= 0:
		printerr("soldier attack path: could not launch the peer")
		return false
	var passed := await _stage_player(map, origin, path)
	FileAccess.open(path + ".stop", FileAccess.WRITE).close()
	await wait_until(func() -> bool: return not OS.is_process_running(pid), 3.0)
	if OS.is_process_running(pid):
		OS.kill(pid)
		passed = false
	for peer in get_multiplayer().get_peers():
		get_multiplayer().disconnect_peer(peer)
	await physics_frame
	return passed


func _stage_player(map: TileMap, origin: Vector2i, path: String) -> bool:
	if not await wait_until(
		func() -> bool: return not get_multiplayer().get_peers().is_empty(), 15.0
	):
		printerr("soldier attack path: the peer did not join")
		return false
	# Choose the site after the client gets its starting castle.
	var obstacle := _site(map, origin, false)
	if obstacle == Vector2i.MAX:
		printerr("soldier attack path: no player site away from enemy structures")
		return false
	if not map.tree_sprouts().add(obstacle):
		printerr("soldier attack path: could not place the fixture tree at ", obstacle)
		return false
	var trunk := _center(map, obstacle)
	var start := _center(map, obstacle + Vector2i.LEFT * 2)
	var goal := _center(map, obstacle + Vector2i.RIGHT * 2)
	hero().global_position = goal + Vector2(0, 32)
	var plan := FileAccess.open(path, FileAccess.WRITE)
	if plan == null:
		return false
	plan.store_var(goal)
	plan.close()
	return await _observe_on_host(map, start, trunk, goal, path)


func _observe_on_host(
	map: TileMap, start: Vector2, trunk: Vector2, goal: Vector2, path: String
) -> bool:
	var world := map.get_parent()
	if not await wait_until(func() -> bool: return _victim(world, goal) != null, 15.0):
		printerr("soldier attack path: the peer did not reach the fixture")
		return false
	var victim := _victim(world, goal)
	var health: PlayerHealth = victim.get_node("Health")
	var initial_hp := health.health
	var soldier := _spawn_soldier(PEER_SOLDIER, start)
	await physics_frame
	if soldier == null or soldier.can_stand_at(trunk):
		return false
	var detoured := await _crossed(soldier, trunk, start)
	var hit := false
	if detoured:
		await snapshot("player-detour")
		hit = await wait_until(func() -> bool: return health.health < initial_hp, 4.0)
	await snapshot("player-hit" if hit else "player-stall")
	var synced := false
	if hit:
		synced = await wait_until(func() -> bool: return FileAccess.file_exists(path + ".hit"), 5.0)
	print(
		(
			"soldier attack path: player detour=%s hit=%s peer received hit and position=%s"
			% [detoured, hit, synced]
		)
	)
	soldier.queue_free()
	return detoured and hit and synced


func _attack_structure(map: TileMap, obstacle: Vector2i) -> bool:
	step("host soldier approaches an enemy barracks behind a solid wall")
	var anchor := obstacle + BARRACKS_OFFSET
	var id: int = map.place_structure(StructurePlacer.load_named(BARRACKS), anchor, 2)
	var wall: Array[Vector2i] = [obstacle]
	if id <= 0 or not map.place_wall_cells(wall, 1):
		printerr("soldier attack path: could not place the barracks and wall")
		return false
	var trunk := _center(map, obstacle)
	var start := _center(map, obstacle + Vector2i.LEFT * 2)
	hero().global_position = _center(map, anchor) + Vector2(0, 40)
	var buildings: BuildingHealth = current_scene.get_node("World/BuildingHealth")
	var initial_hp := buildings.hp(id)
	var soldier := _spawn_soldier(STRUCTURE_SOLDIER, start)
	await physics_frame
	if soldier == null or soldier.can_stand_at(trunk):
		return false
	var detoured := await _crossed(soldier, trunk, start)
	var hit := false
	if detoured:
		await snapshot("structure-detour")
		hit = await wait_until(func() -> bool: return buildings.hp(id) < initial_hp, 4.0)
	await snapshot("structure-hit" if hit else "structure-stall")
	print(
		(
			"soldier attack path: structure detour=%s hp %d -> %d"
			% [detoured, initial_hp, buildings.hp(id)]
		)
	)
	return detoured and hit


func _crossed(soldier: Soldier, trunk: Vector2, start: Vector2) -> bool:
	return await wait_until(
		func() -> bool:
			return (
				soldier.global_position.x >= trunk.x
				and absf(soldier.global_position.y - start.y) > 5.0
			),
		4.0
	)


func _spawn_soldier(name: String, at: Vector2) -> Soldier:
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	return requests.spawn_saved({"name": name, "owner": 1, "pos": at, "order": "hold", "seed": 11})


func _victim(world: Node, goal: Vector2) -> Node2D:
	for peer in get_multiplayer().get_peers():
		var body := world.get_node_or_null(str(peer)) as Node2D
		if body != null and body.global_position.distance_to(goal) < 2.0:
			return body
	return null


func _launch_client(path: String) -> int:
	var args := PackedStringArray()
	for key in ["XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME"]:
		var parent := OS.get_environment(key)
		if parent.is_empty():
			return -1
		args.append(key + "=" + parent.path_join("attack-client"))
	(
		args
		. append_array(
			[
				OS.get_executable_path(),
				"--headless",
				"--quiet",
				"--path",
				ProjectSettings.globalize_path("res://"),
				"--script",
				get_script().resource_path,
				"--",
				"--path-client",
				str(_port),
				path,
			]
		)
	)
	return OS.create_process("/usr/bin/env", args)


func _observe_on_client(port: int, path: String) -> bool:
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, 15.0):
		return false
	current_scene.address_entry.text = "127.0.0.1"
	current_scene.add_player_joined(port)
	if not await wait_until(
		func() -> bool: return hero() != null and not get_multiplayer().is_server(), 15.0
	):
		return false
	if not await wait_until(
		func() -> bool:
			return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".stop"),
		15.0
	):
		return false
	var plan := FileAccess.open(path, FileAccess.READ)
	if plan == null:
		return false
	var goal: Vector2 = plan.get_var()
	hero().global_position = goal
	var health: PlayerHealth = hero().get_node("Health")
	var initial_hp := health.health
	var hit := await wait_until(
		func() -> bool:
			var soldier := (
				current_scene.get_node_or_null("World/Soldiers/" + PEER_SOLDIER) as Soldier
			)
			return (
				(
					soldier != null
					and not soldier.is_multiplayer_authority()
					and (
						soldier.global_position.distance_to(goal) <= 14.0
						and health.health < initial_hp
					)
				)
				or FileAccess.file_exists(path + ".stop")
			),
		14.0
	)
	if hit and not FileAccess.file_exists(path + ".stop"):
		FileAccess.open(path + ".hit", FileAccess.WRITE).close()
		await wait_until(func() -> bool: return FileAccess.file_exists(path + ".stop"), 5.0)
	return hit


func _center(map: TileMap, cell: Vector2i) -> Vector2:
	return map.to_global(map.map_to_local(cell))


func _site(map: TileMap, origin: Vector2i, structure: bool) -> Vector2i:
	var barracks := StructurePlacer.load_named(BARRACKS)
	var buildings: BuildingHealth = current_scene.get_node("World/BuildingHealth")
	for y in range(-24, 21):
		for x in range(-24, 25):
			var cell := origin + Vector2i(x, y)
			var clear := true
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var at := cell + Vector2i(dx, dy)
					if not map.predicted_clear(at) or map.has_wall(at) or not map.is_drawn(at):
						clear = false
			if not clear:
				continue
			if structure:
				if map.can_place_structure(barracks, cell + BARRACKS_OFFSET).is_empty():
					return cell
			elif (
				map.tree_sprouts().sprout_tile(cell) != WorldMap.NO_PLANT
				and buildings.nearest_enemy(_center(map, cell), 96.0, 1).is_empty()
			):
				return cell
	return Vector2i.MAX
