extends "res://tests/helpers/test_helpers.gd"

const WorldChunks := preload("res://Scripts/world/world_chunks.gd")
const SITE := Vector2i(19, -59)


func _test_sawmill_production_save() -> int:
	var scene := mount_main_scene()
	var world: TileMap = scene.get_node("World/worldMap")
	world.set_process(false)
	var params := _spawn_params(11, 0.003)
	scene.world_params = params
	world.apply_map_params(params)
	var inventory: Inventory = scene.get_node("Inventory")
	inventory.add(Inventory.STONE, 15)
	world.generate_chunk(world.map_to_local(SITE))
	var tree := SITE + Vector2i.DOWN
	world.set_cell(1, tree, TileCatalog.SOURCE_ID, TileCatalog.TREE)
	WorldChunks.advance_time(world, 45.0)
	var ok: bool = (
		ConstructionPlacer.new(world).place(BuildCosts.SAWMILL, [SITE], inventory)
		and world.cut_choppable(tree) != null
		and not world.has_tree(tree)
		and _check_cycles(scene, world, inventory)
	)
	scene.queue_free()
	await process_frame
	if not ok:
		printerr("FAIL sawmill production: timing, save, legacy load or demolition")
	return 0 if ok else 1


func _check_cycles(scene: Node, world: TileMap, inventory: Inventory) -> bool:
	WorldChunks.advance_time(world, 29.75)
	if _pending(world).x != 0:
		return false
	WorldChunks.advance_time(world, 0.25)
	if _pending(world).x != 6:
		return false
	WorldChunks.advance_time(world, 30.0)
	return _pending(world).x == 12 and _check_reload(scene, world, inventory)


func _check_reload(scene: Node, world: TileMap, inventory: Inventory) -> bool:
	WorldChunks.advance_time(world, 15.25)
	var saved: Dictionary = scene.get_node("CanvasLayer1/InGameMenu").save_world()
	if saved["error"] != "":
		return false
	var result := MapSave.load_world(saved["path"])
	DirAccess.remove_absolute(saved["path"])
	var loaded: WorldSave = result["world"]
	if loaded == null:
		return false
	world.apply_map_params(loaded.params)
	world.get_node("../ProductionUpgrades").restore_stockpiles(loaded.production_stockpiles)
	if StructureSaves.restore(loaded.structures, world) != 1:
		return false
	WorldChunks.advance_time(world, 14.5)
	if _pending(world).x != 12:
		return false
	WorldChunks.advance_time(world, 0.25)
	if (
		_pending(world).x != 18
		or ConstructionRemover.new(world).remove(SITE, 1, inventory).is_empty()
	):
		return false
	WorldChunks.advance_time(world, 120.0)
	return _pending(world).x == 18 and _legacy_cycle(world)


func _legacy_cycle(world: TileMap) -> bool:
	var legacy := {
		WorldSave.chunk_key(SITE):
		{
			WorldSave.cell_key(SITE):
			{
				"structure": "sawmill",
				"owner": 1,
			}
		}
	}
	if StructureSaves.restore(legacy, world) != 1:
		return false
	WorldChunks.advance_time(world, 29.75)
	if _pending(world).x != 18:
		return false
	WorldChunks.advance_time(world, 0.25)
	return _pending(world).x == 24 and _check_level_round_trip(world)


func _check_level_round_trip(world: TileMap) -> bool:
	if world.replace_structures([["sawmill", 1, SITE, 0, 1, false, 100, 14]]) != 1:
		return false
	if world.structure_placement_at(SITE).get("upgrade_level") != 14:
		return false
	var saved := StructureSaves.to_changes(world)
	if StructureSaves.restore(saved, world) != 1:
		return false
	WorldChunks.advance_time(world, 30.0)
	return (
		world.structure_placement_at(SITE).get("upgrade_level") == 14 and _pending(world).x == 114
	)


func _pending(world: TileMap) -> Vector2i:
	return world.get_node("../ProductionUpgrades").stockpile_for(1)
