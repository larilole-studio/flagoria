extends "res://tests/helpers/test_helpers.gd"

const PeerWorldFixture := preload("res://tests/helpers/peer_world_fixture.gd")

const Fixture := preload("res://tests/helpers/ruin_fixture.gd")


func _test_early_ruins_world_origin() -> int:
	var params := Fixture.params()
	var faults := 0
	for version in [1, 2, 3]:
		var path := "res://tests/fixtures/world_save_v%d.json" % version
		var world: WorldSave = MapSave.load_world(path).get("world")
		if world == null:
			printerr("FAIL early ruins: could not read legacy world ", version)
			faults += 1
			continue
		faults += await _expect_no_ruins(world.params, world)
	faults += await _expect_no_ruins(params, WorldSave.new(params))

	var saved := MapSave.save_map(params, "ruins_map_input_only")
	if saved.get("error") != "":
		printerr("FAIL early ruins: could not write map inputs")
		return faults + 1
	var path: String = saved.path
	var loaded_error: String = root.get_node("MapGen").load_map_inputs(path)
	if loaded_error == "":
		faults += await _expect_no_ruins(params, null)
	else:
		printerr("FAIL early ruins: could not import map inputs: ", loaded_error)
		faults += 1
	var cli := mount_main_scene()
	var loaded: Dictionary = cli.server_params_from_args(PackedStringArray(["--params=" + path]))
	var fresh: Dictionary = cli.server_params_from_args(PackedStringArray())
	if loaded.get("fresh_world", false) or not fresh.get("fresh_world", false):
		printerr("FAIL early ruins: dedicated startup did not distinguish imported inputs")
		faults += 1
	cli.queue_free()
	DirAccess.remove_absolute(path)
	return faults


func _test_early_ruins_claimed_save() -> int:
	var scene := _host(Fixture.params(), null)
	if scene == null:
		return 1
	var saved := _save_claimed_site(scene)
	await _close_host(scene)
	if saved.get("error") != "":
		printerr("FAIL early ruins: save failed: ", saved.error)
		return 1
	var path: String = saved.path
	var world: WorldSave = MapSave.load_world(path).get("world")
	DirAccess.remove_absolute(path)
	if world == null:
		printerr("FAIL early ruins: could not load claimed world")
		return 1
	var rehost := _host(world.params, world)
	if rehost == null:
		return 1
	var map: TileMap = rehost.get_node("World/worldMap")
	var claimed: Dictionary = map.structure_placement_at(Fixture.GATE)
	var chart: MapChart = rehost.get_node("CanvasLayer1/MapChart")
	var still_home := StartCastle.home_anchor(map, 1) == Fixture.HOME
	var duplicate_home: Variant = StartCastle.place_for_peer(map, 1)
	var passed: bool = (
		still_home
		and duplicate_home == null
		and claimed.get("owner") == 1
		and chart.castle_markers().get(Fixture.GATE) == 1
		and claimed.get("rotation", 0) == 0
		and not claimed.get("start_castle", false)
		and int(claimed.get("home_owner", 0)) == 0
	)
	await _close_host(rehost)
	if not passed:
		printerr("FAIL early ruins: restored ruin %s home=%s" % [claimed, still_home])
		return 1
	return 0


func _save_claimed_site(scene: Node) -> Dictionary:
	var map: TileMap = scene.get_node("World/worldMap")
	var chart: MapChart = scene.get_node("CanvasLayer1/MapChart")
	if chart.castle_markers().get(Fixture.GATE) != 0:
		return {"error": "fresh host did not produce the fixture ruin"}
	var capture := scene.get_node("World/TowerCapture") as TowerCapture
	var stand := map.to_global(map.map_to_local(Fixture.OUTSIDE))
	var mobs := scene.get_node("World/Mobs") as MobSpawner
	var mob := mobs.spawn_on_land(
		{"name": "ruin_guard", "type": MobCatalog.SLIME, "pos": stand, "seed": 43}
	)
	if mob == null or capture.tick(TowerCapture.CAPTURE_TIME + 1.0):
		return {"error": "a mob started a neutral castle claim or the fixture could not spawn"}
	scene.add_player(1)
	var hero := scene.get_node("World/1") as CharacterBody2D
	hero.global_position = stand
	var health := hero.get_node("Health") as PlayerHealth
	capture.tick(TowerCapture.CAPTURE_TIME + 1.0)
	capture.tick(TowerCapture.CAPTURE_TIME + 1.0)
	if health.bombs != 5:
		return {"error": "initial ruin claim must award two bombs once"}
	var claimed: Dictionary = map.structure_placement_at(Fixture.GATE)
	if claimed.get("owner") != 1:
		var near := capture.sides_near(map.to_global(map.map_to_local(Fixture.GATE)))
		return {
			"error":
			(
				"could not prepare a claimed castle: nearby %s state %s"
				% [near, capture.capture_snapshot()]
			)
		}
	return scene.save_world("early_ruin_claimed")


func _expect_no_ruins(params: MapGenParams, world: WorldSave) -> int:
	var scene := _host(params, world)
	if scene == null:
		return 1
	var map: TileMap = scene.get_node("World/worldMap")
	var neutral_castles := 0
	for row: Dictionary in map.placed_structures().values():
		if row.name == "castle" and row.owner == 0:
			neutral_castles += 1
	await _close_host(scene)
	if neutral_castles > 0:
		printerr("FAIL early ruins: restored or imported input gained neutral castles")
		return 1
	return 0


func _host(params: MapGenParams, world: WorldSave) -> Node:
	var udp := PacketPeerUDP.new()
	if udp.bind(0) != OK:
		printerr("FAIL early ruins: could not reserve a UDP port")
		return null
	var port := udp.get_local_port()
	udp.close()
	var scene := mount_main_scene()
	if PeerWorldFixture.open(scene, params, port, world, true) != OK:
		printerr("FAIL early ruins: could not start the peer fixture")
		scene.queue_free()
		return null
	return scene


func _close_host(scene: Node) -> void:
	scene.multiplayer.multiplayer_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	scene.queue_free()
	await process_frame
	MapGen.reset_to_defaults()
