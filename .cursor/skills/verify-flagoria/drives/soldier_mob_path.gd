## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49
## map: medium
## Keep a mob still to isolate the soldier's approach around a solid tree.


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var soldiers: SoldierRequests = current_scene.get_node("World/Soldiers")
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.set_physics_process(false)
	mobs.clear_mobs()
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var tree := _clear_site(map, origin)
	if tree == Vector2i.MAX:
		printerr("soldier mob path: no clear site")
		done(false)
		return
	map.tree_sprouts().add(tree)
	var trunk := map.to_global(map.map_to_local(tree))
	var start := trunk + Vector2(-32, 0)
	var goal := trunk + Vector2(32, 0)
	hero().global_position = goal + Vector2(0, 32)
	var soldier := soldiers.spawn_saved({"owner": 1, "pos": start, "order": "hold", "seed": 11})
	var mob := (
		mobs.get_node("MultiplayerSpawner").spawn(
			{"name": "mob_path", "type": MobCatalog.SLIME, "pos": goal, "seed": 11}
		)
		as Mob
	)
	mob.set_physics_process(false)
	var initial_hp := mob.hp
	await physics_frame
	if soldier == null or soldier.can_stand_at(trunk):
		printerr("soldier mob path: the tree must block the soldier's feet")
		done(false)
		return

	step("pursue a mob across a solid tree")
	var detoured := await wait_until(
		func() -> bool:
			return (
				soldier.global_position.x >= trunk.x
				and absf(soldier.global_position.y - start.y) > 5.0
			),
		4.0
	)
	if not detoured:
		await snapshot("mob-pursuit-stall")
		printerr("soldier mob path: stalled at ", soldier.global_position, " with goal ", goal)
		done(false)
		return
	await snapshot("mob-pursuit-detour")
	var hit := await wait_until(func() -> bool: return mob.hp < initial_hp, 5.0)
	await snapshot("mob-pursuit-hit")
	done(hit and not soldier.can_stand_at(trunk))


func _clear_site(map: TileMap, origin: Vector2i) -> Vector2i:
	for radius in range(4, 21):
		for y in [-radius, radius]:
			for x in range(-radius, radius + 1):
				var cell := origin + Vector2i(x, y)
				if _clear_route(map, cell):
					return cell
	return Vector2i.MAX


func _clear_route(map: TileMap, tree: Vector2i) -> bool:
	for y in range(-2, 3):
		for x in range(-2, 3):
			var cell := tree + Vector2i(x, y)
			if not map.predicted_clear(cell) or map.has_wall(cell):
				return false
	return true
