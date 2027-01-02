extends "res://tests/helpers/test_helpers.gd"

const WorldChunks := preload("res://Scripts/world/world_chunks.gd")
const SITE := Vector2i(19, -59)


func _test_mine_production_save() -> int:
	var scene := mount_main_scene()
	var world: TileMap = scene.get_node("World/worldMap")
	world.set_process(false)
	var params := _spawn_params(11, 0.003)
	scene.world_params = params
	world.apply_map_params(params)
	var inventory: Inventory = scene.get_node("Inventory")
	inventory.add(Inventory.WOOD, 30)
	WorldChunks.advance_time(world, 45.0)
	var placer := ConstructionPlacer.new(world)
	var ok: bool = (
		placer.place(BuildCosts.MINE, [SITE], inventory)
		and world.destroy_decor(SITE + Vector2i.DOWN)
		and _check_cycles(scene, world, inventory)
		and _check_level_round_trip(scene, world)
		and _check_dormant_stockpile(scene, world)
	)
	scene.queue_free()
	await process_frame
	if not ok:
		printerr("FAIL mine production: timing, save, levels or demolition")
	return 0 if ok else 1


func _check_cycles(scene: Node, world: TileMap, inventory: Inventory) -> bool:
	WorldChunks.advance_time(world, 29.75)
	if _pending(world).y != 0:
		return false
	WorldChunks.advance_time(world, 0.25)
	if _pending(world).y != 4:
		return false
	WorldChunks.advance_time(world, 30.0)
	return _pending(world).y == 8 and _check_reload(scene, world, inventory)


func _check_reload(scene: Node, world: TileMap, inventory: Inventory) -> bool:
	WorldChunks.advance_time(world, 15.25)
	if not _reload(scene, world):
		return false
	WorldChunks.advance_time(world, 14.5)
	if _pending(world).y != 8:
		return false
	WorldChunks.advance_time(world, 0.25)
	if (
		_pending(world).y != 12
		or ConstructionRemover.new(world).remove(SITE, 1, inventory).is_empty()
	):
		return false
	WorldChunks.advance_time(world, 120.0)
	return _pending(world).y == 12 and _legacy_cycle(world)


func _legacy_cycle(world: TileMap) -> bool:
	var legacy := {
		WorldSave.chunk_key(SITE):
		{
			WorldSave.cell_key(SITE):
			{
				"structure": "mine",
				"owner": 1,
				"production_elapsed": 45.0,
			}
		}
	}
	if StructureSaves.restore(legacy, world) != 1:
		return false
	WorldChunks.advance_time(world, 14.75)
	if _pending(world).y != 12:
		return false
	WorldChunks.advance_time(world, 0.25)
	return _pending(world).y == 16


func _check_level_round_trip(scene: Node, world: TileMap) -> bool:
	if world.replace_structures([["mine", 1, SITE, 0, 1, false, 100, 1]]) != 1:
		return false
	WorldChunks.advance_time(world, 30.0)
	if _pending(world).y != 24:
		return false
	if world.replace_structures([["mine", 1, SITE, 0, 1, false, 100, 14]]) != 1:
		return false
	if not _reload(scene, world) or world.structure_placement_at(SITE).get("upgrade_level") != 14:
		return false
	WorldChunks.advance_time(world, 30.0)
	return (
		_pending(world).y == 80
		and world.replace_structures(world.structures_for_sync(true)) == 1
		and world.structure_placement_at(SITE).get("upgrade_level") == 14
	)


func _reload(scene: Node, world: TileMap) -> bool:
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
	return StructureSaves.restore(loaded.structures, world) == 1


func _pending(world: TileMap) -> Vector2i:
	return world.get_node("../ProductionUpgrades").stockpile_for(1)


func _check_dormant_stockpile(scene: Node, world: TileMap) -> bool:
	var dormant := 2147483648
	if world.replace_structures([["mine", dormant, SITE, 0, 1, false, 25, 0]]) != 1:
		return false
	var producers := world.get_node("../ProductionUpgrades") as ProductionUpgrades
	WorldChunks.advance_time(world, 28800.0)
	if producers.stockpile_for(dormant) != Vector2i(0, 80):
		return false
	if not _reload(scene, world):
		return false
	return (
		producers.stockpile_for(dormant) == Vector2i(0, 80)
		and world.structure_placement_at(SITE).get("owner") == dormant
	)
