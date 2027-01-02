extends "res://tests/helpers/test_helpers.gd"
## Land inside city walls, limited by each flag's range (#279).

const ORIGIN := Vector2i(-10, 11)
const FIRST_TOWER := ORIGIN + Vector2i(2, 3)
const SECOND_TOWER := ORIGIN + Vector2i(5, 3)
const MINE_SITE := ORIGIN + Vector2i(5, 3)


func _setup_city(owner := 1) -> Dictionary:
	## An 8x5 ring with a 6x3 interior, cleared for two wooden towers.
	var scene = mount_seeded_tree_world(42, 0.0)
	var world = scene.get_node("World/worldMap")
	var ring: Array[Vector2i] = []
	for y in 5:
		for x in 8:
			var cell := ORIGIN + Vector2i(x, y)
			world.cut_grown(cell)
			if not world.pick_decor(cell):
				world.destroy_decor(cell)
			if x in [0, 7] or y in [0, 4]:
				ring.append(cell)
	var tower := StructurePlacer.load_named("tower_wood")
	var id: int = world.place_structure(tower, FIRST_TOWER, owner)
	if id <= 0 or not world.place_wall_cells(ring):
		printerr("FAIL land_score: could not build the fixture (tower id %d)" % id)
		scene.queue_free()
		return {}
	return {
		"scene": scene,
		"world": world,
		"id": id,
		"land": scene.get_node("World/LandScore"),
		"points": scene.get_node("Points")
	}


func _test_production_land_payout() -> int:
	var city := _setup_city()
	if city.is_empty():
		return 1
	var scene: Node = city["scene"]
	var map: TileMap = city["world"]
	var mine := StructurePlacer.load_named("mine")
	if map.place_structure(mine, MINE_SITE, 1) <= 0:
		scene.queue_free()
		return 1
	var inventory: Inventory = scene.get_node("Inventory")
	var producers: ProductionUpgrades = scene.get_node("World/ProductionUpgrades")
	var cities: Cities = scene.get_node("World/Cities")
	cities.tick()
	map.mine_production.advance(30.0)
	var first_paid := inventory.count_of(Inventory.STONE) == 4 and producers.stockpile_for(1).y == 0
	map.mine_production.advance(30.0)
	var second_paid := (
		inventory.count_of(Inventory.STONE) == 8 and producers.stockpile_for(1).y == 0
	)
	var requests: StructureRequests = scene.get_node("World/StructureRequests")
	var opened := requests.host_erase_wall(ORIGIN + Vector2i.RIGHT)
	cities.tick()
	map.mine_production.advance(30.0)
	var stockpiled := inventory.count_of(Inventory.STONE) == 8 and producers.stockpile_for(1).y == 4
	scene.queue_free()
	await process_frame
	if not (first_paid and second_paid and opened and stockpiled):
		printerr(
			"FAIL production land payout: expected two deposits, then stockpile after opening the wall"
		)
		return 1
	return 0


func _test_production_land_payout_two_players() -> int:
	var port := _free_udp_port()
	var host_peer := ENetMultiplayerPeer.new()
	var client_peer := ENetMultiplayerPeer.new()
	if port == 0 or host_peer.create_server(port, 1) != OK:
		return 1
	if client_peer.create_client("127.0.0.1", port) != OK:
		host_peer.close()
		return 1
	var owner := client_peer.get_unique_id()
	var city := _setup_city(owner)
	if city.is_empty():
		client_peer.close()
		host_peer.close()
		return 1
	var host: Node = city["scene"]
	var map: TileMap = city["world"]
	var mine := StructurePlacer.load_named("mine")
	var placed: bool = map.place_structure(mine, MINE_SITE, owner) > 0
	var client := mount_main_scene()
	var server := SceneMultiplayer.new()
	var replica := SceneMultiplayer.new()
	set_multiplayer(server, host.get_path())
	set_multiplayer(replica, client.get_path())
	server.multiplayer_peer = host_peer
	replica.multiplayer_peer = client_peer
	map.set_process(false)
	var paid := false
	if placed and await _client_connected(server, client_peer):
		var inventory: Inventory = client.get_node("Inventory")
		var hud := client.find_child("ResourceHud", true, false) as ResourceHud
		hud.bind(inventory)
		var producers: ProductionUpgrades = host.get_node("World/ProductionUpgrades")
		map.mine_production.advance(30.0)
		paid = (
			await wait_until(func() -> bool: return hud.stone_label.text == "4", 5000)
			and host.get_node("Inventory").peer_balance(owner) == Vector2i(0, 4)
			and host.get_node("Inventory").count_of(Inventory.STONE) == 0
			and producers.stockpile_for(owner) == Vector2i.ZERO
		)
	client_peer.close()
	host_peer.close()
	set_multiplayer(null, client.get_path())
	set_multiplayer(null, host.get_path())
	client.queue_free()
	host.queue_free()
	await process_frame
	if not paid:
		printerr("FAIL production land payout: the client's mine must pay only the client")
		return 1
	return 0


func _test_production_land_payout_dormant_save() -> int:
	const OWNER := 2147483648
	var city := _setup_city(OWNER)
	if city.is_empty():
		return 1
	var scene: Node = city["scene"]
	var map: TileMap = city["world"]
	var params := _spawn_params(42, 0.0)
	scene.world_params = params
	var previous := WorldSave.new(params)
	previous.client_progress["fixture"] = {"owner": OWNER, "wood": 7, "stone": 11}
	scene.get_node("PlayerSessions").load_progress(previous)
	var mine := StructurePlacer.load_named("mine")
	if map.place_structure(mine, MINE_SITE, OWNER) <= 0:
		scene.queue_free()
		return 1
	scene.get_node("World/Cities").tick()
	map.mine_production.advance(60.0)
	var saved: Dictionary = scene.save_world("territory-payout-fixture")
	var saved_path: String = saved["path"]
	var loaded: WorldSave = (
		MapSave.load_world(saved_path)["world"] if saved["error"] == "" else null
	)
	if not saved_path.is_empty():
		DirAccess.remove_absolute(saved_path)
	var persisted := (
		loaded != null
		and PlayerSave.balance_of(loaded.client_progress.get("fixture", {})) == Vector2i(7, 19)
		and loaded.production_stockpiles.is_empty()
	)
	scene.queue_free()
	await process_frame
	if not persisted:
		printerr("FAIL production land payout: the dormant balance must survive a world save")
		return 1
	return 0


func _test_land_score_range() -> int:
	## #279: one flag covers 3+4+3 interior cells. Both flags cover all 18,
	## with the overlap scored once. Breaking the ring removes the score.
	print("-- test_land_score_range")
	var t := _setup_city()
	if t.is_empty():
		return 1
	var old_range := LandScore.range_cells
	var old_enabled := LandScore.enabled
	LandScore.range_cells = 2
	LandScore.enabled = true
	var land: LandScore = t["land"]
	var points: Points = t["points"]
	var board: ScoreboardPanel = t["scene"].get_node("CanvasLayer1/ScoreboardPanel")
	var requests: StructureRequests = t["scene"].get_node("World/StructureRequests")
	board.bind(points, 1)
	var fail := 0
	if land.select_cell(FIRST_TOWER + Vector2i.UP) != t["id"] or land.ring_radius_px() != 32.0:
		printerr("FAIL land_score_range: could not select the flag's 32 px ring")
		fail += 1
	for expected: int in [10, 18, 0]:
		if (
			expected == 18
			and (
				t["world"].place_structure(
					StructurePlacer.load_named("tower_wood"), SECOND_TOWER, 1
				)
				<= 0
			)
		):
			printerr("FAIL land_score_range: could not place the second tower")
			fail += 1
		if expected == 0 and not requests.host_erase_wall(ORIGIN + Vector2i.RIGHT):
			printerr("FAIL land_score_range: could not open the ring")
			fail += 1
		land.tick()
		var rows := board.sorted_rows()
		if (
			points.total_of(1) != expected
			or not rows.any(func(row): return row[0] == 1 and row[1] == expected)
		):
			printerr(
				(
					"FAIL land_score_range: expected %d points, got %d and scoreboard %s"
					% [expected, points.total_of(1), rows]
				)
			)
			fail += 1
		if expected == 0 and t["scene"].get_node("World/Cities").cities.has(t["id"]):
			printerr("FAIL land_score_range: city survived an open ring")
			fail += 1
	t["scene"].queue_free()
	LandScore.range_cells = old_range
	LandScore.enabled = old_enabled
	return fail


func _test_land_score_client_skips() -> int:
	## A connecting client awards no points for the same closed city that
	## scores 10 points offline.
	print("-- test_land_score_client_skips")
	var t := _setup_city()
	if t.is_empty():
		return 1
	var old_range := LandScore.range_cells
	var old_enabled := LandScore.enabled
	LandScore.range_cells = 2
	LandScore.enabled = true
	var path: NodePath = t["land"].get_path()
	var api := SceneMultiplayer.new()
	set_multiplayer(api, path)
	var peer := ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1", _free_udp_port())
	api.multiplayer_peer = peer
	t["land"].tick()
	var client_total: int = t["points"].total_of(1)
	peer.close()
	set_multiplayer(null, path)
	t["land"].tick()
	var offline_total: int = t["points"].total_of(1)
	t["scene"].queue_free()
	LandScore.range_cells = old_range
	LandScore.enabled = old_enabled
	if client_total != 0 or offline_total != 10:
		printerr(
			(
				"FAIL land_score_client_skips: client scored %d and offline scored %d"
				% [client_total, offline_total]
			)
		)
		return 1
	return 0


func _test_tower_selection_clears_on_structure_replace() -> int:
	print("-- test_tower_selection_clears_on_structure_replace")
	var t := _setup_city()
	if t.is_empty():
		return 1
	var land: LandScore = t["land"]
	var map: TileMap = t["world"]
	var flag := FIRST_TOWER + Vector2i.UP
	var initial := land.select_cell(flag)
	var rows: Array = map.structures_for_sync(true)
	map.replace_structures(rows)
	var cleared := land.selected_tower == -1
	var reopened := land.select_cell(flag)
	t["scene"].queue_free()
	if initial != t["id"] or not cleared or reopened != initial:
		printerr(
			"FAIL tower_selection: replacing placements should clear selection and allow reopening"
		)
		return 1
	return 0


func _test_land_score_reuses_unchanged() -> int:
	## Unchanged territory keeps the cached count across later physics frames.
	print("-- test_land_score_reuses_unchanged")
	var t := _setup_city()
	if t.is_empty():
		return 1
	var old_range := LandScore.range_cells
	var old_enabled := LandScore.enabled
	LandScore.range_cells = 2
	LandScore.enabled = true
	var land: LandScore = t["land"]
	land.set_physics_process(false)
	land.tick()
	var first := land.recounts
	var scored: int = t["points"].total_of(1)
	land.set_physics_process(true)
	for _i in 8:
		await physics_frame
	var later := land.recounts
	var still: int = t["points"].total_of(1)
	t["scene"].queue_free()
	LandScore.range_cells = old_range
	LandScore.enabled = old_enabled
	if first < 1 or later != first or scored != 10 or still != 10:
		printerr(
			(
				"FAIL land_score_reuses_unchanged: recounts %d then %d, score %d then %d"
				% [first, later, scored, still]
			)
		)
		return 1
	return 0


func _capture_tower(world: TileMap, tower_id: int, owner: int) -> void:
	var rows: Array = world.structures_for_sync(true)
	for row in rows:
		if row.size() >= 5 and int(row[4]) == tower_id:
			row[1] = owner
	world.replace_structures(rows)


func _reload_saved_world(scene: Node, world: TileMap) -> bool:
	scene.world_params = _spawn_params(42, 0.0)
	var saved_result: Dictionary = scene.get_node("CanvasLayer1/InGameMenu").save_world()
	if saved_result["error"] != "":
		printerr("FAIL land_score_tracks_territory: save %s" % saved_result["error"])
		return false
	var loaded := MapSave.load_world(saved_result["path"])
	DirAccess.remove_absolute(saved_result["path"])
	if loaded["error"] != "":
		printerr("FAIL land_score_tracks_territory: load %s" % loaded["error"])
		return false
	var saved: WorldSave = loaded["world"]
	world.apply_map_params(saved.params)
	world.restore_object_changes(saved.object_changes)
	StructureSaves.restore(saved.structures, world)
	scene.get_node("World/Cities").tick()
	return true


func _test_land_score_tracks_territory() -> int:
	## Wall, flag, capture and save/load each match the fixture totals.
	print("-- test_land_score_tracks_territory")
	var t := _setup_city()
	if t.is_empty():
		return 1
	var old_range := LandScore.range_cells
	var old_enabled := LandScore.enabled
	LandScore.range_cells = 2
	LandScore.enabled = true
	var land: LandScore = t["land"]
	var points: Points = t["points"]
	var world: TileMap = t["world"]
	var requests: StructureRequests = t["scene"].get_node("World/StructureRequests")
	land.set_physics_process(false)
	var fail := 0
	land.tick()
	if points.total_of(1) != 10:
		printerr("FAIL land_score_tracks_territory: fixture scored %d" % points.total_of(1))
		fail += 1
	if not _reload_saved_world(t["scene"], world):
		fail += 1
	else:
		land.tick()
		if land.covered_of(1) != 10:
			printerr("FAIL land_score_tracks_territory: load scored %d" % land.covered_of(1))
			fail += 1
	var second: int = world.place_structure(
		StructurePlacer.load_named("tower_wood"), SECOND_TOWER, 1
	)
	land.tick()
	if second <= 0 or points.total_of(1) != 18:
		printerr("FAIL land_score_tracks_territory: second flag scored %d" % points.total_of(1))
		fail += 1
	if second > 0 and not world.remove_structure(second):
		printerr("FAIL land_score_tracks_territory: could not remove the second flag")
		fail += 1
	land.tick()
	if points.total_of(1) != 10:
		printerr("FAIL land_score_tracks_territory: removed flag scored %d" % points.total_of(1))
		fail += 1
	_capture_tower(world, t["id"], 2)
	land.tick()
	if points.total_of(1) != 0 or land.covered_of(2) != 10:
		printerr(
			(
				"FAIL land_score_tracks_territory: capture scored %d and peer 2 covered %d"
				% [points.total_of(1), land.covered_of(2)]
			)
		)
		fail += 1
	if not requests.host_erase_wall(ORIGIN + Vector2i.RIGHT):
		printerr("FAIL land_score_tracks_territory: could not open the ring")
		fail += 1
	land.tick()
	if land.covered_of(2) != 0:
		printerr(
			"FAIL land_score_tracks_territory: open ring still covered %d" % land.covered_of(2)
		)
		fail += 1
	t["scene"].queue_free()
	LandScore.range_cells = old_range
	LandScore.enabled = old_enabled
	return fail
