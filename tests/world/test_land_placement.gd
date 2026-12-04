extends "res://tests/helpers/test_helpers.gd"

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const VOID := Vector2i(100000, 100000)


func _test_void_placements() -> int:
	var failures := 0
	for seed_value in [11, 49, 83]:
		var scene := mount_seeded_tree_world(seed_value, 0.0)
		var map: WorldMap = scene.get_node("World/worldMap")
		var land := map.resolve_player_spawn()
		var shore := _shore_cell(map, land)
		failures += _expect(map.is_open_sea(VOID), "void fixture, seed %d" % seed_value)
		failures += _expect(map.is_open_sea(shore), "shore fixture")
		var nearest: Variant = WorldCellQueries.nearest_land(map, shore)
		failures += _expect(
			(
				nearest is Vector2i
				and shore.distance_to(nearest) == 1.0
				and not map.is_open_sea(nearest)
				and nearest == WorldCellQueries.nearest_land(map, shore)
			),
			"deterministic adjacent land"
		)
		failures += _check_buildings(scene, map, shore)
		failures += _check_units(scene, map, land)
		scene.queue_free()
		await process_frame
	return failures


func _check_buildings(scene: Node, map: WorldMap, shore: Vector2i) -> int:
	var failures := 0
	var placer := ConstructionPlacer.new(map)
	var rows := []
	for kind in BuildCosts.NAMED_STRUCTURES:
		var name: String = BuildCosts.NAMED_STRUCTURES[kind]
		rows.append([name, 1, VOID])
		failures += _expect(not placer.place_for_peer(kind, [VOID], 1, null), name)
	failures += _expect(map.replace_structures(rows) == 0, "void structure snapshot")
	var saved_mine := {
		WorldSave.chunk_key(VOID):
		{WorldSave.cell_key(VOID): {"structure": "mine", "owner": 1, "production_elapsed": 2.0}}
	}
	failures += _expect(StructureSaves.restore(saved_mine, map) == 0, "void saved mine")
	failures += _expect(not map.place_wall_cells([VOID], 1), "void wall")
	failures += _expect(placer.place_planks_for_peer([VOID], null).is_empty(), "floating plank")
	var generated: GeneratedBuildings = scene.get_node("World/GeneratedBuildings")
	failures += _expect(not generated.generate(VOID, 4, 4, 11, 0), "void generated building")
	failures += _expect(map.place_start_castle(1), "legal land castle")
	failures += _expect(not placer.place_planks_for_peer([shore], null).is_empty(), "legal plank")
	failures += _expect(
		map.has_bridge(shore) and WorldCellQueries.is_standable(map, shore), "walkable bridge"
	)
	return failures


func _check_units(scene: Node, map: WorldMap, land: Vector2i) -> int:
	var failures := 0
	var outside := map.map_to_local(VOID)
	var mobs: MobSpawner = scene.get_node("World/Mobs")
	for type in MobCatalog.names() + [MobCatalog.TRADER]:
		var data := {"name": "void_" + type, "type": type, "pos": outside, "seed": 11}
		failures += _expect(mobs.spawn_unit(data) == null, "void " + type)
	var raid := {"name": "void_raider", "type": MobCatalog.SLIME, "pos": outside, "seed": 11}
	failures += _expect(mobs.spawn_unit(raid) == null, "void raider")
	var troops: SoldierRequests = scene.get_node("World/Soldiers")
	failures += _expect(
		troops.spawn_saved({"pos": outside, "owner": 1}) == null, "void saved soldier"
	)
	failures += _expect(SoldierRequests.spawn_cell(map, VOID, 0) == Vector2.INF, "void training")
	var hero := add_combat_actor(scene, map.map_to_local(land))
	var original: Vector2 = hero.position
	hero.set("replicated_position", outside)
	failures += _expect(hero.position == original, "void hero position")
	PlayerSave.apply(scene, hero, {"position": [outside.x, outside.y]})
	failures += _expect(hero.position == original, "void saved hero")
	return failures


func _shore_cell(map: WorldMap, from: Vector2i) -> Vector2i:
	for radius in range(1, 100):
		for offset in [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT]:
			var shore: Vector2i = from + offset * radius
			if map.is_open_sea(shore) and WorldCellQueries.is_buildable(map, shore - offset):
				return shore
	return Vector2i.MAX


func _expect(ok: bool, label: String) -> int:
	if not ok:
		printerr("FAIL void_placements: ", label)
	return 0 if ok else 1
