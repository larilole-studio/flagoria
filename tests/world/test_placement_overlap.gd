extends "res://tests/helpers/test_helpers.gd"

const DEFENSES := [DefenseStats.WOOD, DefenseStats.BALLISTA, "castle", "guard_post"]


func _test_placement_overlap() -> int:
	print("-- test_placement_overlap")
	var main := mount_seeded_tree_world(11, 0.0)
	var map: TileMap = main.get_node("World/worldMap")
	var faults := _check_defense_placements(map)
	await free_ui_scene(main)
	if faults == 0:
		print("PASS test_placement_overlap: every defense rejects castles and palisades")
	return faults


func _check_defense_placements(map: TileMap) -> int:
	var defenses: Array[Structure] = []
	for name in DEFENSES:
		defenses.append(StructurePlacer.load_named(name))
	var anchor := Vector2i.MAX
	var spawn: Vector2i = map.resolve_player_spawn()
	for y in range(-16, 17):
		for x in range(-16, 17):
			var cell := spawn + Vector2i(x, y)
			if defenses.all(
				func(defense): return map.can_place_structure(defense, cell).is_empty()
			):
				anchor = cell
				break
		if anchor != Vector2i.MAX:
			break
	if anchor == Vector2i.MAX:
		printerr("FAIL placement overlap: no clear defense site")
		return 1
	var castle: int = map.place_structure(StructurePlacer.load_named("castle"), anchor, 1)
	if castle <= 0:
		printerr("FAIL placement overlap: could not place the castle fixture")
		return 1
	var faults := _check_rejected(map, defenses, anchor, "castle")
	map.remove_structure(castle)
	# Occupy a cell inside the footprint while leaving the anchor itself clear.
	var wall: Array[Vector2i] = [anchor + Vector2i.UP]
	if not map.place_wall_cells(wall, 1):
		printerr("FAIL placement overlap: could not place the palisade fixture")
		return faults + 1
	return faults + _check_rejected(map, defenses, anchor, "palisade")


func _check_rejected(
	map: TileMap, defenses: Array[Structure], anchor: Vector2i, obstacle: String
) -> int:
	var faults := 0
	for defense in defenses:
		var reasons: Array[String] = map.can_place_structure(defense, anchor)
		var id: int = map.place_structure(defense, anchor, 2)
		if id > 0:
			map.remove_structure(id)
		if id > 0 or reasons != [StructurePlacer.OVERLAPS_STRUCTURE]:
			printerr(
				(
					"FAIL placement overlap: %s against %s, id %d, reasons %s"
					% [defense.name, obstacle, id, reasons]
				)
			)
			faults += 1
	return faults
