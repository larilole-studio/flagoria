extends "res://tests/helpers/test_helpers.gd"


func _test_hero_draws_over_wall_face() -> int:
	print("-- test_hero_draws_over_wall_face")
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var map: TileMap = scene.get_node("World/worldMap")
	map.clear()
	for x in range(6, 16):
		for y in range(6, 14):
			map.set_cell(0, Vector2i(x, y), TileCatalog.SOURCE_ID, TileCatalog.GRASS_A)
	# A wide, two-row wall section can also cover a whole formation.
	for x in range(8, 13):
		for y in range(7, 9):
			map.set_cell(1, Vector2i(x, y), TileCatalog.SOURCE_ID, TileCatalog.WALL_H)
	var center := map.to_global(map.map_to_local(Vector2i(10, 8)))
	var edge := center + Vector2(0, 8)
	var front_z := map.get_layer_z_index(6) + 1

	var hero = load("res://Scripts/player/character_body_2d.tscn").instantiate()
	hero.name = str(scene.multiplayer.get_unique_id())
	scene.get_node("World").add_child(hero)
	hero.set_physics_process(false)
	var mob: Mob = load("res://Mobs/mob.tscn").instantiate()
	mob.setup(MobCatalog.SLIME, edge, 49)
	scene.get_node("World/Mobs").add_child(mob)
	mob.set_physics_process(false)
	await process_frame
	var fail := await _check_draw_order(hero, "hero", edge, 10, 4, front_z)
	fail += await _check_draw_order(mob, "slime", edge, 5, 2, front_z)
	var troops: SoldierRequests = scene.get_node("World/Soldiers")
	var member_hp := int(MobCatalog.stat(MobCatalog.SOLDIER, "hp"))
	for member_count in [1, 5, 20]:
		var anchors: Array[Vector2i] = []
		for x in range(member_count):
			anchors.append(Vector2i(x, 0))
		var soldier := (
			troops
			. spawn_saved(
				{
					"owner": 1,
					"pos": edge,
					"order": "hold",
					"members": anchors,
					"hp": member_hp * member_count,
				}
			)
		)
		soldier.set_physics_process(false)
		# Tall formations still graze where a single standing frame is clear.
		var graze: int = {1: 9, 5: 12, 20: 22}[member_count]
		var deep: int = {1: 3, 5: -4, 20: 2}[member_count]
		fail += await _check_draw_order(
			soldier, "soldier %d" % member_count, edge, graze, deep, front_z
		)
		soldier.queue_free()
		await process_frame

	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_hero_draws_over_wall_face")
	return fail


func _check_draw_order(
	body: Node2D, kind: String, edge: Vector2, graze: int, deep: int, front_z: int
) -> int:
	var fail := 0
	for sample in [[graze, front_z], [deep, 0], [graze, front_z], [40, 0]]:
		body.global_position = edge + Vector2(0, sample[0])
		await process_frame
		if body.z_index != sample[1]:
			printerr(
				(
					"FAIL %s: %d px from wall edge, z %d, want %d"
					% [kind, sample[0], body.z_index, sample[1]]
				)
			)
			fail += 1
	return fail
