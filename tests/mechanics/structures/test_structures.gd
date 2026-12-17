extends "res://tests/helpers/test_helpers.gd"
## Structure files: parse, export, lenient paste and errors.

const StructureArt := preload("res://Scripts/mechanics/structures/structure_art.gd")


func _test_structure_round_trip() -> int:
	## Every shipped res://structures/*.txt parses with no errors, its name
	## matches the file name, and it re-exports byte for byte.
	print("-- test_structure_round_trip")
	var fail := 0
	var files := Array(DirAccess.get_files_at("res://structures")).filter(
		func(f): return f.ends_with(".txt")
	)
	if not "barracks.txt" in files:
		printerr("FAIL structure_round_trip: barracks.txt is missing")
		fail += 1
	for file in files:
		var text := FileAccess.get_file_as_string("res://structures/" + file)
		var result := Structure.parse(text)
		if result["structure"] == null:
			printerr("FAIL structure_round_trip %s: %s" % [file, "; ".join(result["errors"])])
			fail += 1
			continue
		var s: Structure = result["structure"]
		if s.name + ".txt" != file:
			printerr("FAIL structure_round_trip %s: name is %s" % [file, s.name])
			fail += 1
		if s.to_text() != text:
			printerr(
				(
					"FAIL structure_round_trip %s is not canonical, re-export:\n%s"
					% [file, s.to_text()]
				)
			)
			fail += 1
	if fail == 0:
		print("PASS test_structure_round_trip (%d files)" % files.size())
	return fail


func _test_castle_keeps_native_ground() -> int:
	print("-- test_castle_keeps_native_ground")
	var castle := StructurePlacer.load_named("castle")
	if castle == null:
		printerr("FAIL castle_keeps_native_ground: castle did not load")
		return 1
	var footprint := StructurePlacer.footprint(castle, Vector2i.ZERO)
	for cell: Vector2i in footprint:
		var ground: Dictionary = footprint[cell][0]
		if not ground.is_empty():
			printerr("FAIL castle_keeps_native_ground: %s paints %s" % [cell, ground["tile"]])
			return 1
	print("PASS test_castle_keeps_native_ground")
	return 0


func _test_barracks_keeps_native_ground() -> int:
	print("-- test_barracks_keeps_native_ground")
	var barracks := StructurePlacer.load_named("barracks")
	if barracks == null or barracks.size != Vector2i(5, 4) or barracks.anchor != Vector2i(2, 3):
		printerr("FAIL barracks_keeps_native_ground: footprint or anchor changed")
		return 1
	var exits := [Vector2i(0, -3), Vector2i(-2, -1), Vector2i(2, -1), Vector2i.ZERO]
	var footprint := StructurePlacer.footprint(barracks, Vector2i.ZERO)
	if footprint.size() != 20:
		printerr("FAIL barracks_keeps_native_ground: expected all 20 cells to be reserved")
		return 1
	for cell: Vector2i in footprint:
		var ground: Dictionary = footprint[cell][0]
		var object: Dictionary = footprint[cell][1]
		if not ground.is_empty():
			printerr("FAIL barracks_keeps_native_ground: %s paints %s" % [cell, ground["tile"]])
			return 1
		if ("hero_exit" in object.get("attributes", [])) != exits.has(cell):
			printerr("FAIL barracks_keeps_native_ground: entry changed at ", cell)
			return 1
	if footprint[Vector2i.ZERO][1].get("tile") != "WALL_GATE_H":
		printerr("FAIL barracks_keeps_native_ground: gate changed")
		return 1
	print("PASS test_barracks_keeps_native_ground")
	return 0


func _test_tower_keeps_native_ground() -> int:
	print("-- test_tower_keeps_native_ground")
	var tower := StructurePlacer.load_named("tower_wood")
	if tower == null or tower.size != Vector2i(3, 3) or tower.anchor != Vector2i(1, 2):
		printerr("FAIL tower_keeps_native_ground: footprint or anchor changed")
		return 1
	var footprint := StructurePlacer.footprint(tower, Vector2i.ZERO)
	if footprint.size() != 9:
		printerr("FAIL tower_keeps_native_ground: expected all nine cells to be reserved")
		return 1
	for cell: Vector2i in footprint:
		var ground: Dictionary = footprint[cell][0]
		if not ground.is_empty():
			printerr("FAIL tower_keeps_native_ground: %s paints %s" % [cell, ground["tile"]])
			return 1
	print("PASS test_tower_keeps_native_ground")
	return 0


func _test_structure_lenient_paste() -> int:
	## CRLF, ``` fences, tab indentation and blank lines parse to the same structure.
	print("-- test_structure_lenient_paste")
	var text := FileAccess.get_file_as_string("res://tests/fixtures/test_fort.txt")
	var pasted := "\n\n```\n" + text.replace("\n  ", "\n\t").replace("\n", "\r\n") + "```\n\n"
	var result := Structure.parse(pasted)
	if result["structure"] == null or result["structure"].to_text() != text:
		printerr("FAIL structure_lenient_paste: %s" % "; ".join(result["errors"]))
		return 1
	print("PASS test_structure_lenient_paste")
	return 0


func _test_structure_rejects() -> int:
	## Each broken variant of the test fort gives one error naming the problem.
	print("-- test_structure_rejects")
	var fail := 0
	var good := FileAccess.get_file_as_string("res://tests/fixtures/test_fort.txt")
	var cases := [
		["# = WALL_H auto", "# = WALL_NOPE auto", "unknown tile WALL_NOPE"],
		["# = WALL_H auto", "# = WALL_V auto", "WALL_V is not allowed on the object layer"],
		["s = SAND", "s = TREE", "TREE is not allowed on the ground layer"],
		["  #...#", "  #..#", "object row 2: 4 characters"],
		["  #...#", "  #.X.#", "object row 2: 'X' is not in the legend"],
		["  T = WALL_POST", "  T = WALL_POST\n  T = BUSH", "'T' is defined twice"],
		["  T = WALL_POST", "  T = WALL_POST\n  . = BUSH", "legend character '.'"],
		["  T = WALL_POST", "  T = WALL_POST\n  b = BUSH", "'b' is never used"],
		["# = WALL_H auto", "# = WALL_H solid", "unknown attribute 'solid'"],
		["size: 5x4", "size: 17x4", "size must be WxH"],
		["anchor: 2,3", "anchor: 2,4", "anchor 2,4 is outside"],
		["flagoria-structure 1", "flagoria-structure 2", "expected 'flagoria-structure 1'"],
		["name: test_fort", "name: Test Fort", "name must match"],
		["anchor: 2,3\n", "", "missing 'anchor:'"],
		["  ##G##\n", "  ##G##\n  #####\n", "object: 5 rows, size says 4"],
	]
	for c in cases:
		var errors := _structure_errors(good.replace(c[0], c[1]))
		if errors.size() != 1 or not c[2] in errors[0]:
			printerr("FAIL structure_rejects want '%s', got %s" % [c[2], errors])
			fail += 1
	var empty := _structure_errors(
		"flagoria-structure 1\nname: x\nversion: 1\nsize: 1x1\nanchor: 0,0\nlegend:\nobject:\n  .\n"
	)
	if empty.size() != 1 or not "object layer is empty" in empty[0]:
		printerr("FAIL structure_rejects want 'object layer is empty', got %s" % [empty])
		fail += 1
	if fail == 0:
		print("PASS test_structure_rejects (%d cases)" % (cases.size() + 1))
	return fail


func _test_structure_export_filter() -> int:
	## Android exports use "all_resources", which leaves .txt files out of the
	## APK unless every preset includes structures/*.txt.
	print("-- test_structure_export_filter")
	var presets := ConfigFile.new()
	if presets.load("res://export_presets.cfg") != OK:
		printerr("FAIL structure_export_filter: cannot read export_presets.cfg")
		return 1
	var fail := 0
	for section in presets.get_sections():
		if section.count(".") != 1:
			continue
		var filters := str(presets.get_value(section, "include_filter", "")).split(",", false)
		if not "structures/*.txt" in Array(filters).map(func(f): return f.strip_edges()):
			printerr(
				"FAIL structure_export_filter: %s include_filter lacks structures/*.txt" % section
			)
			fail += 1
	if fail == 0:
		print("PASS test_structure_export_filter")
	return fail


func _test_tower_art_has_no_ground_shadow() -> int:
	print("-- test_tower_art_has_no_ground_shadow")
	for owner: int in [-1, 0, 1, 2]:
		var image := StructureArt.tower_texture(owner).get_image()
		if image.detect_alpha() != Image.ALPHA_BIT:
			printerr(
				"FAIL tower art must have only opaque and transparent pixels for owner ", owner
			)
			return 1
		if image.get_pixel(24, 32) != Color("#2a2238"):
			printerr("FAIL tower body outline was changed for owner ", owner)
			return 1
	print("PASS test_tower_art_has_no_ground_shadow")
	return 0
