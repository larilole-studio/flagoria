extends "res://tests/helpers/test_helpers.gd"

const WorldChunks := preload("res://Scripts/world/world_chunks.gd")

const MINE := &"mine"
const ROCK_WARNING := "not adjacent to a rock"


func _test_place_mine() -> int:
	print("-- test_place_mine")
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var map: TileMap = scene.get_node("World/worldMap")
	var inventory: Inventory = scene.get_node("Inventory")
	inventory.add(Inventory.WOOD, 15)
	inventory.add(Inventory.STONE, 4)
	var placer := ConstructionPlacer.new(map)
	var params := _spawn_params(11, 0.003)
	map.apply_map_params(params)
	var sites := _mine_sites(map)
	var fail := 0
	if sites.is_empty():
		printerr("FAIL place_mine: no fixture sites")
		fail = 1
	else:
		var good: Array[Vector2i] = [sites.good]
		var diagonal: Array[Vector2i] = [sites.diagonal]
		var rock: Array[Vector2i] = [sites.rock]
		if (
			placer.can_place(MINE, diagonal, inventory) != [ROCK_WARNING]
			or ROCK_WARNING not in placer.can_place(MINE, rock, inventory)
			or placer.place(MINE, diagonal, inventory)
			or inventory.count_of(Inventory.WOOD) != 15
		):
			printerr("FAIL place_mine: diagonal or anchor rock qualified")
			fail += 1
		if (
			not placer.can_place(MINE, good, inventory).is_empty()
			or not map.destroy_decor(sites.rock)
			or placer.can_place(MINE, good, inventory) != [ROCK_WARNING]
			or placer.place(MINE, good, inventory)
			or inventory.count_of(Inventory.WOOD) != 15
			or not map.placed_structures().is_empty()
		):
			printerr("FAIL place_mine: destroyed rock qualified")
			fail += 1

		map.apply_map_params(params)
		inventory.spend(Inventory.WOOD, 1)
		if (
			placer.can_place(MINE, good, inventory) != ["not enough wood"]
			or placer.place(MINE, good, inventory)
			or inventory.count_of(Inventory.WOOD) != 14
		):
			printerr("FAIL place_mine: underfunded placement")
			fail += 1
		inventory.add(Inventory.WOOD, 1)
		if (
			placer.footprint_of(MINE, sites.good).size() != 6
			or not placer.place(MINE, good, inventory)
			or inventory.count_of(Inventory.WOOD) != 0
			or inventory.count_of(Inventory.STONE) != 4
			or map.structure_placement_at(sites.good).get("owner") != 1
		):
			printerr("FAIL place_mine: valid placement or charge")
			fail += 1
		else:
			fail += _check_northeast_wall(map, placer, sites.good)
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_place_mine")
	return fail


func _test_producer_cap() -> int:
	var scene := mount_main_scene()
	var map: TileMap = scene.get_node("World/worldMap")
	var inventory: Inventory = scene.get_node("Inventory")
	var params := _inland_params(11)
	params.water_max_alt = 2.0
	map.apply_map_params(params)
	var failures := 0
	var kinds: Array[String] = []
	for producer in WorldChunks.resource_producers(map):
		var structure: String = producer.structure_kind()
		kinds.append(structure)
		var build_key: Variant = BuildCosts.NAMED_STRUCTURES.find_key(structure)
		var build_kind := StringName(build_key if build_key != null else "")
		var errors := _producer_errors(structure, true)
		if errors.is_empty():
			inventory.restore_balance(Vector2i(999, 999))
			if not _check_producer_cap(map, inventory, build_kind, 5 * kinds.size()):
				errors = _producer_errors(structure, false)
		if not errors.is_empty():
			printerr("FAIL producer contract: ", structure, " ", errors)
			failures += 1
	if "mine" not in kinds or "sawmill" not in kinds:
		printerr("FAIL producer contract: mine and sawmill must be registered")
		failures += 1
	scene.queue_free()
	await process_frame
	return failures


func _producer_errors(kind: String, cap_enforced: bool) -> Array[String]:
	var errors: Array[String] = []
	if (
		not BuildingLevels.is_producer(kind)
		or not BuildingLevels.valid_upgrade(kind, 1)
		or BuildingLevels.price(kind, 1) == Vector2i.ZERO
		or BuildingLevels.cycle_seconds(kind) <= 0.0
		or BuildingLevels.per_cycle(kind, 0) <= 0
		or BuildingLevels.per_cycle(kind, 1) <= BuildingLevels.per_cycle(kind, 0)
	):
		errors.append("missing usable level profile")
	if not cap_enforced:
		errors.append("missing enforced placement cap")
	return errors


func _test_producer_contract_self_test() -> int:
	if _producer_errors("unlevelled_producer", true) != ["missing usable level profile"]:
		printerr("FAIL producer contract: accepted a producer without levels")
		return 1
	if _producer_errors("mine", false) != ["missing enforced placement cap"]:
		printerr("FAIL producer contract: accepted a producer without a cap")
		return 1
	return 0


func _check_producer_cap(map: TileMap, inventory: Inventory, kind: StringName, row: int) -> bool:
	var placer := ConstructionPlacer.new(map)
	var cap := int(Tuning.value(ConstructionPlacer.PRODUCER_CAP))
	if not BuildCosts.is_requestable(kind) or cap <= 0:
		return false
	for i in range(cap + 1):
		var anchor := Vector2i(100 + 4 * i, row)
		var cells: Array[Vector2i] = [anchor]
		for cell in placer.footprint_of(kind, anchor):
			map.set_cell(0, cell, TileCatalog.SOURCE_ID, TileCatalog.GRASS_A)
		var source := anchor + Vector2i.DOWN
		map.set_cell(0, source, TileCatalog.SOURCE_ID, TileCatalog.GRASS_A)
		if kind == BuildCosts.MINE:
			map.set_cell(map.GROUND_DECOR_LAYER, source, TileCatalog.SOURCE_ID, TileCatalog.STONES)
		if kind == BuildCosts.SAWMILL:
			map.set_cell(1, source, TileCatalog.SOURCE_ID, TileCatalog.TREE)
		if not placer.can_place_geometry(kind, cells).is_empty():
			printerr("FAIL producer cap: invalid fixture at ", cells)
			return false
		if i == cap:
			var reasons := placer.can_place(kind, cells, inventory)
			var balance := BuildCosts.balance(inventory)
			var placements: int = map.placed_structures().size()
			if (
				reasons == ["kingdom cap reached (%d)" % cap]
				and not placer.place(kind, cells, inventory)
				and not placer.place_for_peer(kind, cells, 1, inventory)
				and BuildCosts.balance(inventory) == balance
				and map.placed_structures().size() == placements
			):
				return true
			printerr("FAIL producer cap: ", kind, " at its limit returned ", reasons)
			return false
		if not placer.place(kind, cells, inventory):
			printerr("FAIL producer cap: ", kind, " refused at ", i + 1)
			return false
	return false


func _check_northeast_wall(map: TileMap, placer: ConstructionPlacer, anchor: Vector2i) -> int:
	var id: int = map.structure_placement_at(anchor)["id"]
	var attachment := NodePath("ProductionAttachments%d" % id)
	var cells: Array[Vector2i] = [anchor + Vector2i(1, -2)]
	var refusal := placer.can_place_geometry(BuildCosts.WALL_BLOCK, cells)
	if not refusal.is_empty() or not map.place_wall_cells(cells, 1):
		printerr("FAIL place_mine: northeast join refused %s" % [refusal])
		return 1
	var drew := map.has_node(attachment)
	var approach_clear: bool = map.predicted_clear(anchor)
	map.erase_wall_cells(cells)
	if not drew or map.has_node(attachment) or not approach_clear:
		printerr("FAIL place_mine: northeast footing or cart approach")
		return 1
	return 0


func _mine_sites(map: TileMap) -> Dictionary:
	var rock := Vector2i(19, -58)
	var good := Vector2i(19, -59)
	var diagonal := Vector2i(18, -59)
	if not map.has_live_rock(rock):
		return {}
	return {"good": good, "diagonal": diagonal, "rock": rock}
