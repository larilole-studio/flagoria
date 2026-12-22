extends "res://tests/helpers/test_helpers.gd"

const Batch := preload("res://tests/net/test_regrow_batch.gd")


func _test_late_join_snapshot() -> int:
	print("-- test_late_join_snapshot")
	var api := Batch.FakeApi.new()
	api.id = 2
	api.sender = 1
	var scene = open_rpc_test_scene(api)
	var map_gen = root.get_node("MapGen")
	var previous_params: MapGenParams = map_gen.params
	var params := MapGenParams.make_defaults()
	params.altitude_seed = 11
	params.moisture_seed = 12
	params.temperature_seed = 13
	params.items_seed = 14
	params.biome_seed = 15
	scene.receive_map_params(
		params.to_dict(), Vector2(24, 16), {}, [["tower_wood", 1, Vector2i(1, 0), 0, 37, false]]
	)
	var points := scene.get_node("Points") as Points
	points.apply_join_totals({1: 5}, PackedStringArray(["mob_8"]))
	var world := scene.get_node("World/worldMap") as TileMap
	var placement: Dictionary = world.placed_structures().get(37, {})
	var fail := 0
	if scene.world_params.altitude_seed != 11 or scene.world_params.biome_seed != 15:
		printerr("FAIL late join snapshot: host terrain seeds were not applied")
		fail += 1
	if placement.get("name") != "tower_wood" or placement.get("owner") != 1:
		printerr("FAIL late join snapshot: tower placement and owner did not carry over")
		fail += 1
	if points.total_of(1) != 5:
		printerr("FAIL late join snapshot: expected five earned points, got ", points.total_of(1))
		fail += 1
	await close_rpc_test_scene(scene)
	map_gen.params = previous_params
	if fail == 0:
		print("PASS test_late_join_snapshot")
	return fail
