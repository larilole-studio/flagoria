extends "res://tests/helpers/test_helpers.gd"

const PeerWorldFixture := preload("res://tests/helpers/peer_world_fixture.gd")

const Fixture := preload("res://tests/helpers/ruin_fixture.gd")
const ANCHOR := Vector2i(12, 12)
const APPROACH := ANCHOR + Vector2i.LEFT
const RESERVED := ANCHOR + Vector2i(3, 2)
const PRICE := Vector2i(40, 30)


func _test_castle_foundation_finish() -> int:
	var scene := mount_main_scene()
	var map: TileMap = scene.get_node("World/worldMap")
	var params := Fixture.params(44)
	map.apply_map_params(params)
	scene.world_params = params
	var foundation := StructurePlacer.load_named("castle_foundation")
	if foundation == null or map.place_structure(foundation, ANCHOR, 1, 1) == 0:
		scene.queue_free()
		printerr("FAIL foundation finish: could not place the rotated fixture")
		return 1
	var saved: Dictionary = scene.save_world("castle_foundation_finish_fixture")
	scene.queue_free()
	await process_frame
	if saved.get("error") != "":
		printerr("FAIL foundation finish: could not save the incomplete site")
		return 1
	var world: WorldSave = MapSave.load_world(saved.path).get("world")
	DirAccess.remove_absolute(saved.path)
	if world == null:
		printerr("FAIL foundation finish: could not reload the incomplete world")
		return 1

	scene = mount_main_scene()
	if PeerWorldFixture.open(scene, world.params, _free_udp_port(), world) != OK:
		scene.queue_free()
		printerr("FAIL foundation finish: could not host the saved world")
		return 1
	var failure := _exercise_finish(scene)
	scene.multiplayer.multiplayer_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	scene.queue_free()
	await process_frame
	MapGen.reset_to_defaults()
	if not failure.is_empty():
		printerr("FAIL foundation finish: ", failure)
	return int(not failure.is_empty())


func _exercise_finish(scene: Node) -> String:
	var map: TileMap = scene.get_node("World/worldMap")
	var foundation: Dictionary = map.structure_placement_at(ANCHOR)
	var fixture_failure := _check_fixture(map, foundation)
	if not fixture_failure.is_empty():
		return fixture_failure

	var actor := add_combat_actor(scene, map.map_to_local(APPROACH))
	var inventory: Inventory = scene.get_node("Inventory")
	var requests: FoundationRequests = scene.get_node("World/FoundationRequests")
	inventory.restore_balance(PRICE - Vector2i(0, 1))
	if (
		requests.host_finish_foundation(ANCHOR, 1)
		or map.structure_placement_at(ANCHOR) != foundation
		or BuildCosts.balance(inventory) != PRICE - Vector2i(0, 1)
	):
		return "insufficient funds changed the foundation or balance"

	inventory.restore_balance(PRICE * 2)
	actor.position = map.map_to_local(ANCHOR + Vector2i.LEFT * 20)
	var far_finished := requests.host_finish_foundation(ANCHOR, 1)
	actor.position = map.map_to_local(ANCHOR + Vector2i.RIGHT)
	if (
		far_finished
		or requests.host_finish_foundation(ANCHOR, 1)
		or map.structure_placement_at(ANCHOR) != foundation
		or BuildCosts.balance(inventory) != PRICE * 2
	):
		return "an out-of-range or obstructed finish changed the foundation or balance"

	actor.position = map.map_to_local(APPROACH)
	if not requests.host_finish_foundation(ANCHOR, 1):
		return "the valid finish request was rejected"
	var cities: Cities = scene.get_node("World/Cities")
	if not cities.cities.has(foundation.id):
		return "the finished castle did not register its city"
	return _finished_castle(map, inventory, foundation.id)


func _check_fixture(map: TileMap, foundation: Dictionary) -> String:
	if (
		foundation.get("name") != "castle_foundation"
		or foundation.get("rotation") != 1
		or foundation.get("owner") != 1
	):
		return "save did not restore the owned rotated foundation"
	var wall_cells: Array[Vector2i] = [RESERVED]
	var geometry := ConstructionPlacer.new(map).can_place_geometry(
		BuildCosts.WALL_BLOCK, wall_cells
	)
	if not geometry.has(ConstructionPlacer.OCCUPIED):
		return "a wall could occupy the future castle plot"
	return ""


func _finished_castle(map: TileMap, inventory: Inventory, placement_id: int) -> String:
	var castle: Dictionary = map.structure_placement_at(ANCHOR)
	if (
		castle.get("name") != "castle"
		or castle.get("anchor") != ANCHOR
		or castle.get("rotation") != 1
		or castle.get("owner") != 1
		or castle.get("start_castle", false)
		or castle.get("id") != placement_id
		or BuildCosts.balance(inventory) != PRICE
	):
		return "the castle did not keep its placement or charge exactly once"
	return ""
