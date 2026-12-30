## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const POPUP := "CanvasLayer1/TowerUpgrade/Rows/"


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.set_physics_process(false)
	mobs.clear_mobs()
	var home := map.local_to_map(map.to_local(hero().global_position))
	var anchor := home + Vector2i(0, -2)
	var flag := anchor + Vector2i.UP
	# The lane starts just beyond the north ring and stays in the camera.
	var wall := flag + Vector2i.UP * 4
	var next_wall := wall + Vector2i.RIGHT
	var walls: Array[Vector2i] = [wall, next_wall]
	for cell: Vector2i in [
		flag + Vector2i.UP * 2, flag + Vector2i.UP * 3, wall, next_wall, wall + Vector2i.UP
	]:
		map.claim_ground(cell, TileCatalog.GRASS_A)
		map.erase_cell(1, cell)
	if map.replace_structures([[DefenseStats.WOOD, 1, anchor, 0, 0, false, 152, 4]]) != 1:
		done(false)
		return
	if not map.place_wall_cells(walls, 2):
		done(false)
		return
	await physics_frame
	await physics_frame
	var target := _spawn_target(mobs, map, wall + Vector2i.UP, "bomb_target")
	if target == null or not await _bombs(map, wall, next_wall):
		done(false)
		return
	target.queue_free()
	await process_frame
	done(await _breach(mobs, map, flag, wall, next_wall))


func _bombs(map: TileMap, wall: Vector2i, next_wall: Vector2i) -> bool:
	step("throw two starter bombs into the same wall run")
	var bombs: BombThrows = current_scene.get_node("World/BombThrows")
	await tap_key(KEY_2)
	for remaining in [8, 2]:
		if not await wait_until(bombs.is_ready.bind(1), 3.0):
			return false
		await tap("attack")
		if not await wait_until(func() -> bool: return map.wall_hp(wall) == remaining, 3.0):
			printerr("tower roles: expected bomb wall HP ", remaining, ", got ", map.wall_hp(wall))
			return false
		if map.wall_hp(next_wall) != remaining:
			return false
	if not await wait_until(
		func() -> bool: return not bombs.has_phase(BombThrows.Phase.BLAST), 1.0
	):
		return false
	await snapshot("two-bombs-walls-standing")
	return true


func _breach(
	mobs: MobSpawner, map: TileMap, flag: Vector2i, wall: Vector2i, next_wall: Vector2i
) -> bool:
	await grant_resources()
	step("inspect the tower's anti-infantry role and buy the siege upgrade")
	await tap_key(KEY_1)
	await tap_cell(flag)
	var stats: Label = current_scene.get_node(POPUP + "Stats")
	if not await wait_until(
		func() -> bool: return stats.is_visible_in_tree() and "Anti-infantry" in stats.text, 3.0
	):
		return false
	await snapshot("anti-infantry-tower")
	await click(POPUP + "Upgrade")
	if not await wait_until(func() -> bool: return "6 wall damage" in stats.text, 3.0):
		return false
	await snapshot("siege-defense-tower")
	await tap_cell(wall + Vector2i.RIGHT * 5)
	if not await wait_until(func() -> bool: return not stats.is_visible_in_tree(), 2.0):
		return false
	step("advance a hostile into cover and wait for the wall impact")
	if _spawn_target(mobs, map, wall + Vector2i.UP, "siege_target") == null:
		return false
	if not await wait_until(func() -> bool: return not map.has_wall(wall), 3.0):
		printerr("tower roles: covered hostile did not draw a siege shot")
		return false
	await snapshot("siege-tower-breach")
	return map.wall_hp(next_wall) == 2


func _spawn_target(mobs: MobSpawner, map: TileMap, cell: Vector2i, name: String) -> Mob:
	var point := map.to_global(map.map_to_local(cell))
	var target := (
		mobs.spawner.spawn(
			{"name": name, "type": MobCatalog.SLIME, "pos": mobs.to_local(point), "seed": 11}
		)
		as Mob
	)
	if target != null:
		target.hp = 20
		target.set_physics_process(false)
	return target
