extends "res://tests/helpers/test_helpers.gd"
## Void rejection through the same spawn and placement methods used by the host.


func _test_void_placement() -> int:
	print("-- test_void_placement")
	var faults := 0
	for seed_value in [5, 11, 49]:
		var main := mount_main_scene()
		var map: TileMap = main.get_node("World/worldMap")
		map.apply_map_params(_spawn_params(seed_value, 0.0))
		var cell := _void_patch(map)
		if cell == Vector2i.MAX:
			printerr("FAIL void placement seed %d: no open sea fixture" % seed_value)
			faults += 1
		else:
			var failures := _attempt_placements(main, map, cell, seed_value)
			if not failures.is_empty():
				printerr("FAIL void placement seed %d accepted %s" % [seed_value, failures])
				faults += 1
		main.queue_free()
		await process_frame
	if faults == 0:
		print("PASS test_void_placement: all unit and structure requests refused on three seeds")
	return faults


func _attempt_placements(
	main: Node, map: TileMap, cell: Vector2i, seed_value: int
) -> Array[String]:
	var failures: Array[String] = []
	var at := map.map_to_local(cell)
	var mobs: MobSpawner = main.get_node("World/Mobs")
	for type_name: String in MobCatalog.TYPES:
		var mob := mobs.spawn_on_land(
			{"name": "rejected_" + type_name, "type": type_name, "pos": at, "seed": seed_value}
		)
		if mob != null:
			failures.append(type_name)
	var raider := mobs.spawn_on_land(
		{"name": "void_raider", "type": MobCatalog.SLIME, "pos": at, "seed": seed_value}
	)
	if raider != null:
		failures.append("raider")
	var traders: TraderPost = main.get_node("World/Traders")
	traders.spawn_near(cell)
	if traders.trader() != null:
		failures.append("trader")
	var soldiers: SoldierRequests = main.get_node("World/Soldiers")
	if soldiers.spawn_saved({"name": "void_soldier", "owner": 1, "pos": at}) != null:
		failures.append("saved soldier")
	if SoldierRequests.spawn_cell(map, cell, 0) != Vector2.INF:
		failures.append("barracks training spawn")
	var spawn := map.map_to_local(map.resolve_player_spawn())
	var actor := add_combat_actor(main, spawn)
	PlayerSave.apply(main, actor, {"position": [at.x, at.y]})
	if actor.position != spawn:
		failures.append("hero loaded position")
	var saved: Array = []
	for kind: StringName in BuildCosts.NAMED_STRUCTURES:
		var name: String = BuildCosts.NAMED_STRUCTURES[kind]
		saved.append({"structure": name, "owner": 1})
		var structure := StructurePlacer.load_named(name)
		if map.place_structure(structure, cell, 1) > 0:
			failures.append(str(kind))
	for record in saved:
		var chunk := {WorldSave.cell_key(cell): record}
		if StructureSaves.restore({WorldSave.chunk_key(cell): chunk}, map) > 0:
			failures.append("saved " + record.structure)
	var cells: Array[Vector2i] = [cell]
	if map.place_wall_cells(cells, 1):
		failures.append("wall")
	var generated: GeneratedBuildings = main.get_node("World/GeneratedBuildings")
	if generated.generate(cell, 6, 6, 11, 0):
		failures.append("generated building")
	return failures


func _void_patch(map: TileMap) -> Vector2i:
	for y in range(-96, 97, 12):
		for x in range(-96, 97, 12):
			var cell := Vector2i(x, y)
			var water := true
			for dy in range(-4, 7):
				for dx in range(-3, 7):
					water = water and map.is_open_sea(cell + Vector2i(dx, dy))
			if water:
				return cell
	return Vector2i.MAX
