extends "res://tests/helpers/test_helpers.gd"

const DORMANT := 2147483654
const RETURNING := 42


func _test_restart_owner_rebind() -> int:
	print("-- test_restart_owner_rebind")
	var scene := mount_main_scene()
	var world := scene.get_node("World/worldMap") as TileMap
	world.set_process(false)
	var params := MapGenParams.make_defaults()
	params.altitude_seed = 11
	params.moisture_seed = 11
	params.temperature_seed = 11
	params.items_seed = 11
	params.biome_seed = 11
	world.apply_map_params(params)
	var anchor := Vector2i(8, 8)
	var captured_anchor := Vector2i(40, 40)
	var seat := DORMANT + 1
	(
		world
		. replace_structures(
			[
				["castle", DORMANT, anchor, 0, 37, true, null, 0, DORMANT],
				["tower_wood", 1, Vector2i(-8, -8), 0, 38, false],
				["castle", 1, captured_anchor, 0, 39, true, null, 0, seat],
			]
		)
	)
	var changed: bool = WallBuilder.rebind_world_owner(world, DORMANT, RETURNING)
	var placements: Dictionary = world.placed_structures()
	var castle: Dictionary = placements.get(37, {})
	var tower: Dictionary = placements.get(38, {})
	var fail := 0
	if not changed or castle.get("owner") != RETURNING or castle.get("home_owner") != RETURNING:
		printerr("FAIL restart owner rebind: restored castle did not move to peer 42: ", castle)
		fail += 1
	if tower.get("owner") != 1 or placements.size() != 3:
		printerr("FAIL restart owner rebind: unrelated structure changed: ", tower)
		fail += 1
	WallBuilder.rebind_world_owner(world, seat, seat + 1)
	StartCastle.release_planned(world, captured_anchor, seat + 1, seat)
	WallBuilder.rebind_world_owner(world, seat, 43)
	if world.structure_placement_at(captured_anchor).get("owner") != 1:
		printerr("FAIL seat release: reassigning the home transferred a captured castle")
		fail += 1
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_restart_owner_rebind")
	return fail
