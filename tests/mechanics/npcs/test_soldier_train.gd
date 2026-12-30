extends "res://tests/helpers/test_helpers.gd"
## Barracks soldier training, follow/hold, save, and tower exclusion (#553).

const SEED := 7


func _barracks_anchor(world, quarter_turns := 0) -> Variant:
	var s: Structure = StructurePlacer.load_named("barracks")
	if s == null:
		return null
	s = Structure.rotated(s, quarter_turns)
	for seed_value in [SEED, 11, 42, 99]:
		world.apply_map_params(_spawn_params(seed_value, 0.0))
		world.generate_chunk(Vector2(0, 0))
		for cell: Vector2i in world.get_used_cells(0):
			var cells: Array = StructurePlacer.footprint(s, cell).keys()
			if cells.is_empty():
				continue
			if cells.all(
				func(c): return world.get_cell_source_id(0, c) != -1 and world.predicted_clear(c)
			):
				return cell
	return null


func _place_barracks(scene, world, peer: int) -> Variant:
	var anchor: Variant = _barracks_anchor(world)
	if anchor == null:
		return null
	var inventory: Inventory = scene.get_node("Inventory")
	var price := BuildCosts.price(BuildCosts.BARRACKS)
	inventory.add(Inventory.WOOD, price.x)
	inventory.add(Inventory.STONE, price.y)
	var placer := ConstructionPlacer.new(world)
	if not placer.place(BuildCosts.BARRACKS, [anchor], inventory):
		return null
	var body: Node2D = scene.get_node("World/" + str(peer))
	body.global_position = world.to_global(world.map_to_local(anchor)) + Vector2(0, 26)
	await process_frame
	return anchor


func _test_soldier_train() -> int:
	print("-- test_soldier_train")
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	scene.world_params = _spawn_params(SEED, 0.0)
	var world = scene.get_node("World/worldMap")
	world.apply_map_params(scene.world_params)
	world.generate_chunk(Vector2(0, 0))
	var peer: int = scene.multiplayer.get_unique_id()
	var body: Node2D = scene.get_node_or_null("World/" + str(peer))
	if body == null:
		body = CharacterBody2D.new()
		body.name = str(peer)
		scene.get_node("World").add_child(body)
	var requests: SoldierRequests = scene.get_node("World/Soldiers")
	var anchor: Variant = await _place_barracks(scene, world, peer)
	if anchor == null:
		printerr("FAIL soldier_train: no barracks")
		scene.queue_free()
		return 1
	var inventory: Inventory = scene.get_node("Inventory")
	for balance in [Vector2i(7, 4), Vector2i(8, 3), Vector2i(7, 3)]:
		BuildCosts.credit(inventory, balance)
		if (
			requests.host_train(peer, anchor)
			or requests.pending_job_count() != 0
			or not requests.soldiers().is_empty()
			or BuildCosts.balance(inventory) != balance
		):
			printerr("FAIL soldier_train: shortage charged or queued a soldier at ", balance)
			scene.queue_free()
			await process_frame
			return fail + 1
		inventory.spend(Inventory.WOOD, balance.x)
		inventory.spend(Inventory.STONE, balance.y)
	BuildCosts.credit(inventory, Vector2i(8, 4))
	var gate: Vector2 = world.to_global(world.map_to_local(anchor))
	body.global_position = gate + Vector2(0, 37)
	if requests.host_train(peer, anchor) or BuildCosts.balance(inventory) != Vector2i(8, 4):
		printerr("FAIL soldier_train: request accepted 29 px beyond the footprint")
		scene.queue_free()
		await process_frame
		return fail + 1
	body.global_position = gate + Vector2(0, 26)
	if not requests.host_train(peer, anchor):
		printerr("FAIL soldier_train: train refused with 8 wood and 4 stone")
		scene.queue_free()
		await process_frame
		return fail + 1
	# Binary fractions keep the two advances exact, with no physics frame between them.
	requests.advance(3.984375)
	if requests.pending_job_count() != 1 or not requests.soldiers().is_empty():
		printerr("FAIL soldier_train: expected one pending job just before four seconds")
		fail += 1
	requests.advance(0.015625)
	var troops := requests.soldiers()
	if (
		requests.pending_job_count() != 0
		or troops.size() != 1
		or str(troops[0].name) != "soldier_%d_0" % peer
		or troops[0].owner_peer != peer
		or troops[0].order != "follow"
		or troops[0].hp != 6
	):
		printerr("FAIL soldier_train: spawn %s" % troops)
		scene.queue_free()
		await process_frame
		return fail + 1
	if BuildCosts.balance(inventory) != Vector2i.ZERO:
		printerr("FAIL soldier_train: training balance %s" % BuildCosts.balance(inventory))
		fail += 1
	inventory.add(Inventory.WOOD, 24)
	inventory.add(Inventory.STONE, 12)
	body.global_position = world.map_to_local(anchor) + Vector2(512, 0)
	if requests.host_train(peer, anchor):
		printerr("FAIL soldier_train: far train accepted")
		fail += 1
	var soldier: Soldier = troops[0]
	var spawn_pos := soldier.global_position
	body.global_position = spawn_pos + Vector2(40, 0)
	for _i in 20:
		soldier.think(0.1)
	var d_after_follow := soldier.global_position.distance_to(body.global_position)
	var start_follow_d := 40.0
	requests.host_set_order(peer)
	for _i in 10:
		var before := soldier.global_position
		soldier.think(0.1)
		body.global_position += Vector2(8, 0)
		if soldier.global_position.distance_to(before) > 1.0:
			printerr("FAIL soldier_train: hold moved")
			fail += 1
			break
	if d_after_follow > SoldierStats.FOLLOW_STOP + 12.0:
		printerr(
			"FAIL soldier_train: follow distance %s from %s" % [d_after_follow, start_follow_d]
		)
		fail += 1
	scene.spawn_mobs()
	scene.get_node("World/Mobs").clear_mobs()
	if not scene.get_node("World/Soldiers").get_node_or_null("soldier_%d_0" % peer):
		printerr("FAIL soldier_train: clear_mobs removed soldier")
		fail += 1
	var capture: TowerCapture = scene.get_node("World/TowerCapture")
	var centre: Vector2 = world.map_to_local(anchor as Vector2i)
	var sides := capture.sides_near(centre)
	if sides.has(StructurePlacer.OWNER_MOBS):
		printerr("FAIL soldier_train: soldier counted as mob capturer")
		fail += 1
	var ws := WorldSave.new(scene.world_params)
	ws.structures = StructureSaves.to_changes(world)
	ws.soldiers = SoldierSaves.capture(scene)
	var row: Dictionary = ws.soldiers[0] if ws.soldiers.size() > 0 else {}
	var saved := MapSave.save_world(ws, "test_soldier_save_%d" % OS.get_process_id())
	if saved["error"] != "":
		printerr("FAIL soldier_train: save %s" % saved["error"])
		fail += 1
	else:
		var loaded := MapSave.load_world(saved["path"])
		if loaded["error"] != "":
			printerr("FAIL soldier_train: load %s" % loaded["error"])
			fail += 1
		elif (
			loaded["world"].soldiers.size() != ws.soldiers.size()
			or str(loaded["world"].soldiers[0].get("name")) != str(ws.soldiers[0].get("name"))
		):
			printerr(
				(
					"FAIL soldier_train: soldiers round trip %s vs %s"
					% [ws.soldiers, loaded["world"].soldiers]
				)
			)
			fail += 1
		DirAccess.remove_absolute(saved["path"])
	for child in requests.get_children():
		if child is Soldier:
			child.queue_free()
	await process_frame
	var restored: Soldier = load(Soldier.SOLDIER_SCENE).instantiate()
	restored.name = str(row.get("name", "soldier_restore"))
	requests.add_child(restored)
	restored.setup_from_save(row)
	if requests.get_node_or_null(str(row.get("name", ""))) == null:
		printerr("FAIL soldier_train: restore spawn")
		fail += 1
	body.global_position = spawn_pos
	fail += _check_training_cap_and_refund(requests, world, inventory, peer, anchor)
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_soldier_train")
	return fail


func _check_training_cap_and_refund(
	requests: SoldierRequests, world: TileMap, inventory: Inventory, peer: int, anchor: Vector2i
) -> int:
	var overrides := Tuning.overrides()
	Tuning.set_value(&"soldiers.cap_per_barracks", 2)
	Tuning.set_value(&"soldiers.train_seconds", 2.5)
	Tuning.set_value(&"soldiers.training_wood", 9)
	Tuning.set_value(&"soldiers.training_stone", 6)
	var before := BuildCosts.balance(inventory)
	var fail := 0
	if not requests.host_train(peer, anchor) or requests.host_train(peer, anchor):
		printerr("FAIL soldier_train: cap should count one living soldier and one pending job")
		fail += 1
	if BuildCosts.balance(inventory) != before - Vector2i(9, 6):
		printerr("FAIL soldier_train: expected exactly one tuned charge")
		fail += 1
	requests.advance(1.5)
	var save := WorldSave.new()
	SoldierSaves.capture_world(save, requests.get_parent().get_parent())
	var loaded := WorldSave.new()
	var saved_data: Dictionary = JSON.parse_string(JSON.stringify(save.world_to_dict()))
	if loaded.world_from_dict(saved_data) != "" or loaded.soldier_training.size() != 1:
		printerr("FAIL soldier_train: pending job did not round trip")
		fail += 1
	requests.restore_training(loaded.soldier_training)
	var placement: Dictionary = world.structure_placement_at(anchor)
	if not world.remove_structure(placement["id"]):
		printerr("FAIL soldier_train: could not remove barracks for refund check")
		fail += 1
	Tuning.set_value(&"soldiers.training_stone", 7)
	requests.advance(0.75)
	if requests.pending_job_count() != 1:
		printerr("FAIL soldier_train: tuned job finished too early")
		fail += 1
	requests.advance(0.25)
	if (
		requests.pending_job_count() != 0
		or requests.soldiers().size() != 1
		or BuildCosts.balance(inventory) != before
	):
		printerr("FAIL soldier_train: failed spawn did not refund the original cost")
		fail += 1
	Tuning.replace_overrides(overrides)
	return fail


func _test_barracks_armour_save() -> int:
	print("-- test_barracks_armour_save")
	var scene := mount_main_scene()
	var world: TileMap = scene.get_node("World/worldMap")
	var requests: SoldierRequests = scene.get_node("World/Soldiers")
	requests.set_physics_process(false)
	var body := Node2D.new()
	body.name = "1"
	world.get_parent().add_child(body)
	var anchor: Variant = await _place_barracks(scene, world, 1)
	if anchor == null:
		scene.queue_free()
		await process_frame
		return 1
	var at := world.map_to_local(world.resolve_player_spawn())
	var foreign := requests.spawn_saved({"name": "foreign", "owner": 2, "pos": at, "order": "hold"})
	var wounded := requests.spawn_saved({"name": "wounded", "owner": 1, "pos": at, "hp": 5})
	var inventory: Inventory = scene.get_node("Inventory")
	var ok := not requests.buy_armour(anchor)
	BuildCosts.credit(inventory, Vector2i(33, 40))
	ok = not requests.buy_armour(anchor) and ok
	var upgrades: ProductionUpgrades = scene.get_node("World/ProductionUpgrades")
	var barracks_id: int = world.structure_placement_at(anchor)["id"]
	ok = upgrades.host_upgrade(barracks_id, 1) and ok
	ok = not requests.buy_armour(anchor) and ok
	BuildCosts.credit(inventory, Vector2i(0, 40))
	ok = ok and not requests.buy_armour(anchor + Vector2i(32, 0))
	ok = ok and requests.buy_armour(anchor)
	ok = ok and not requests.buy_armour(anchor)
	ok = ok and BuildCosts.balance(inventory) == Vector2i(8, 0)
	ok = ok and wounded.armoured and wounded.hp == 9 and not foreign.armoured and foreign.hp == 6

	var save := WorldSave.new()
	SoldierSaves.capture_world(save, scene)
	var loaded := WorldSave.new()
	ok = (
		ok and loaded.world_from_dict(JSON.parse_string(JSON.stringify(save.world_to_dict()))) == ""
	)
	loaded.soldiers.append(
		{"name": "legacy", "owner": 2, "pos": [at.x, at.y], "hp": 3, "members": [[0, 0]]}
	)
	for soldier: Soldier in requests.soldiers():
		soldier.queue_free()
	await process_frame
	requests.armoured_owners.clear()
	ok = ok and SoldierSaves.restore_world(loaded, requests) == 3
	var restored := requests.get_node_or_null("wounded") as Soldier
	var legacy := requests.get_node_or_null("legacy") as Soldier
	ok = ok and restored != null and restored.armoured and restored.hp == 9
	ok = ok and legacy != null and not legacy.armoured and legacy.hp == 5
	BuildCosts.credit(inventory, Vector2i(0, 4))
	ok = ok and not requests.buy_armour(anchor) and requests.host_train(1, anchor)
	requests.advance(4.0)
	var recruit := requests.get_node_or_null("soldier_1_0") as Soldier
	ok = ok and recruit != null and recruit.armoured and recruit.hp == 10
	scene.queue_free()
	await process_frame
	if not ok:
		printerr("FAIL barracks_armour_save: purchase, owner scope, reload, or new recruit")
		return 1
	print("PASS test_barracks_armour_save")
	return 0
