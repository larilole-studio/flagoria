extends "res://tests/helpers/test_helpers.gd"
## Sand bank overlays (Scripts/world/sky_islands.gd, Scripts/world/reed_marsh.gd).


func _test_sand_fringe() -> int:
	## Seed 42 default map: sand keeps its logical ground and picks up bank
	## pieces from nearby grass or marsh. Interior sand and grass get no fringe.
	## Time cost: about 0.2 s in tools/verify.sh.
	print("-- test_sand_fringe")
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	world.apply_map_params(MapCli.params_for("default", "42")["params"])
	const NONE := Vector2i(-1, -1)
	# cell -> [layer 0 atlas, fringe atlas]
	var expected := {
		Vector2i(-31, -53): [TileCatalog.SAND, Vector2i(15, 12)],  # grass all round
		Vector2i(-38, -68): [TileCatalog.SAND, Vector2i(8, 12)],  # grass to the west
		Vector2i(65, -32): [TileCatalog.SAND, NONE],  # sand all round
	}
	for cell in expected:
		world.generate_chunk(world.map_to_local(cell))
		var ground: Vector2i = world.get_cell_atlas_coords(0, cell)
		var fringe: Vector2i = world.get_cell_atlas_coords(SkyIslands.FRINGE_LAYER, cell)
		if ground != expected[cell][0] or fringe != expected[cell][1]:
			printerr(
				(
					"FAIL sand_fringe: %s ground %s fringe %s, want %s"
					% [cell, ground, fringe, expected[cell]]
				)
			)
			fail += 1
	var sand_bank := Vector2i(72, 131)
	world.generate_chunk(world.map_to_local(sand_bank))
	if (
		world.get_cell_atlas_coords(0, sand_bank) != TileCatalog.SAND
		or world.get_cell_source_id(SkyIslands.MARSH_LAYER, sand_bank) != 1
	):
		printerr("FAIL sand_fringe: sand next to swamp did not get a marsh bank")
		fail += 1
	var grass := Vector2i(-30, -53)
	if world.get_cell_source_id(SkyIslands.FRINGE_LAYER, grass) != -1:
		printerr("FAIL sand_fringe: grass cell %s has a fringe" % grass)
		fail += 1
	var fringe_z: int = world.get_layer_z_index(SkyIslands.FRINGE_LAYER)
	if (
		fringe_z != world.get_layer_z_index(0)
		or fringe_z >= world.get_layer_z_index(world.GROUND_DECOR_LAYER)
	):
		printerr("FAIL sand_fringe: fringe layer z %s is not ground z under decor" % fringe_z)
		fail += 1
	scene.queue_free()
	if fail == 0:
		print("PASS test_sand_fringe")
	return fail
