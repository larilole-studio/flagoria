extends "res://tests/helpers/test_helpers.gd"

const PeerWorldFixture := preload("res://tests/helpers/peer_world_fixture.gd")

const Fixture := preload("res://tests/helpers/ruin_fixture.gd")
const Sites := preload("res://Scripts/world/ruined_sites.gd")


func _test_citadel_scoped_claim() -> int:
	var scene := _host()
	if scene == null:
		return 1
	var map: TileMap = scene.get_node("World/worldMap")
	var site := Fixture.nearest_citadel(map)
	var failure := (
		"seeded citadel missing" if site.is_empty() else _exercise_claim(scene, map, site)
	)
	await _close(scene)
	if not failure.is_empty():
		printerr("FAIL citadel claim: ", failure)
	return int(not failure.is_empty())


func _exercise_claim(scene: Node, map: TileMap, site: Dictionary) -> String:
	var cities := scene.get_node("World/Cities") as Cities
	var tower_id := int(map.structure_placement_at(site.towers[0]).id)
	var castle_gate: Vector2i = site.castle + Vector2i.DOWN
	var damaged: Vector2i = site.gate + Vector2i.LEFT * 2
	var broken: Vector2i = site.gate + Vector2i.LEFT * 4
	var removed: Array[Vector2i] = [broken]
	cities.rebuild()
	if not _encloses(cities, tower_id, castle_gate):
		return "interior tower did not close the courtyard"
	map.damage_wall_cell(damaged)
	var breached: bool = map.erase_wall_cells(removed)
	cities.rebuild()
	if not breached or _encloses(cities, tower_id, castle_gate):
		return "a breached ring still closed the courtyard"
	if (
		not map.place_wall_cells(removed)
		or not range(1, 6).all(func(_level: int) -> bool: return map.upgrade_wall_cell(broken))
	):
		return "fixture did not rebuild the breached stone wall"
	var capture := scene.get_node("World/TowerCapture") as TowerCapture
	var stand := map.to_global(map.map_to_local(castle_gate))
	var defending := add_combat_actor(scene, stand)
	capture.tick(TowerCapture.CAPTURE_TIME + 1.0)
	var defender_health := defending.get_node("Health") as PlayerHealth
	if not _group_transferred(map, site, broken, damaged) or defender_health.armour != 2:
		return "first claim did not transfer live members and grant one shield heart"
	defending.global_position = map.to_global(map.map_to_local(Fixture.HOME + Vector2i.DOWN))
	var player_scene := load("res://Scripts/player/character_body_2d.tscn") as PackedScene
	var claiming := player_scene.instantiate() as CharacterBody2D
	claiming.name = "2"
	claiming.position = map.map_to_local(site.towers[0] + Vector2i.RIGHT * 2)
	scene.get_node("World").add_child(claiming)
	var guns := scene.get_node("World/TowerGuns") as TowerGuns
	guns.tick(0.1)
	var fired := guns.cooldown_remaining(tower_id) > 0.0
	claiming.global_position = stand
	capture.tick(TowerCapture.CAPTURE_TIME + 1.0)
	if (
		not fired
		or _owner(map, site.castle) != 2
		or _owner(map, site.towers[0]) != 1
		or (claiming.get_node("Health") as PlayerHealth).armour != 0
	):
		return "tower did not fire or the later capture was not scoped to the castle"
	return ""


func _group_transferred(
	map: TileMap, site: Dictionary, broken: Vector2i, damaged: Vector2i
) -> bool:
	if _owner(map, site.castle) != 1 or map.wall_hp(damaged) != 27:
		return false
	for tower: Vector2i in site.towers:
		if _owner(map, tower) != 1:
			return false
	for cell: Vector2i in site.walls:
		if map.wall_state(cell).get("owner") != (0 if cell == broken else 1):
			return false
	return (
		map.wall_state(site.gate).get("gate", false)
		and map.is_owned_gate(site.gate, 1)
		and not map.is_owned_gate(site.gate, 2)
	)


func _test_citadel_pending_save() -> int:
	var scene := _host()
	if scene == null:
		return 1
	var map: TileMap = scene.get_node("World/worldMap")
	var before: Array = Sites.for_map(map).snapshot()
	var saved: Dictionary = scene.save_world("pending_abandoned_citadel")
	await _close(scene)
	if before.is_empty() or saved.get("error") != "":
		printerr("FAIL citadel save: no pending members or save failed")
		return 1
	var world: WorldSave = MapSave.load_world(saved.path).get("world")
	DirAccess.remove_absolute(saved.path)
	if world == null:
		printerr("FAIL citadel save: could not read world")
		return 1
	scene = _host(world)
	if scene == null:
		return 1
	map = scene.get_node("World/worldMap")
	var restored: Array = Sites.for_map(map).snapshot()
	await _close(scene)
	if restored != before:
		printerr("FAIL citadel save: pending membership did not round-trip")
		return 1
	return 0


func _encloses(cities: Cities, tower: int, cell: Vector2i) -> bool:
	for row: Array in cities.city_snapshot():
		if row[0] == tower:
			return row[2].has(cell)
	return false


func _owner(map: TileMap, cell: Vector2i) -> int:
	return int(map.structure_placement_at(cell).get("owner", -1))


func _host(world: WorldSave = null, seed_value := 43) -> Node:
	var scene := mount_main_scene()
	var params := Fixture.params(seed_value) if world == null else world.params
	if PeerWorldFixture.open(scene, params, _free_udp_port(), world, world == null) == OK:
		return scene
	scene.queue_free()
	printerr("FAIL citadel fixture: could not start the host")
	return null


func _close(scene: Node) -> void:
	scene.multiplayer.multiplayer_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	scene.queue_free()
	await process_frame
	MapGen.reset_to_defaults()


func _test_occupied_ruin_save_and_claim() -> int:
	var scene := _host(null, Fixture.OCCUPIED_SEED)
	if scene == null:
		return 1
	var map: TileMap = scene.get_node("World/worldMap")
	var site := Fixture.nearest_citadel(map)
	var guards := Fixture.living_defenders(
		scene.get_node("World/Soldiers"), site.get("castle", Vector2i.MAX)
	)
	if guards.size() != 2:
		await _close(scene)
		printerr("FAIL occupied ruin: expected two living defenders")
		return 1
	guards[0].take_hit(1, guards[0].hp)
	var home := guards[1].move_target
	var saved: Dictionary = scene.save_world("pending_occupied_citadel")
	await _close(scene)
	if saved.get("error") != "":
		printerr("FAIL occupied ruin: could not save the partially cleared garrison")
		return 1
	var world: WorldSave = MapSave.load_world(saved.path).get("world")
	DirAccess.remove_absolute(saved.path)
	if world == null:
		return 1
	scene = _host(world)
	if scene == null:
		return 1
	var failure := _claim_restored_ruin(scene, site, home)
	await _close(scene)
	if not failure.is_empty():
		printerr("FAIL occupied ruin: ", failure)
	return int(not failure.is_empty())


func _claim_restored_ruin(scene: Node, site: Dictionary, home: Vector2) -> String:
	var map: TileMap = scene.get_node("World/worldMap")
	var chart: MapChart = scene.get_node("CanvasLayer1/MapChart")
	var guard := Fixture.living_defenders(scene.get_node("World/Soldiers"), site.castle)
	if guard.size() != 1 or guard[0].move_target != home or guard[0].order != "guard":
		return "save did not restore exactly the surviving defender at its post"
	if not chart.occupied_ruin_markers().has(site.castle):
		return "restored occupied ruin has no hostile map marker"
	var castle_gate: Vector2i = site.castle + Vector2i.DOWN
	add_combat_actor(scene, map.to_global(map.map_to_local(castle_gate)))
	var capture: TowerCapture = scene.get_node("World/TowerCapture")
	capture.tick(TowerCapture.CAPTURE_TIME + 1.0)
	if _owner(map, site.castle) != 0:
		return "a surviving defender did not block the claim"
	guard[0].take_hit(1, guard[0].hp)
	capture.tick(TowerCapture.CAPTURE_TIME + 1.0)
	var cities: Cities = scene.get_node("World/Cities")
	cities.rebuild()
	var tower_id := int(map.structure_placement_at(site.towers[0]).id)
	if (
		_owner(map, site.castle) != 1
		or chart.occupied_ruin_markers().has(site.castle)
		or chart.castle_markers().get(site.castle) != 1
		or not site.towers.all(func(cell: Vector2i) -> bool: return _owner(map, cell) == 1)
		or not site.walls.all(func(cell: Vector2i) -> bool: return map.wall_state(cell).owner == 1)
		or not map.is_owned_gate(site.gate, 1)
		or not _encloses(cities, tower_id, castle_gate)
		or cities.owner_of(tower_id) != 1
	):
		return "clearing the garrison did not transfer the castle, gate, walls and courtyard"
	return ""
