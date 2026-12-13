extends "res://tests/helpers/test_helpers.gd"

const MINE_WOOD := &"building.mine_wood"
const PLANK_WOOD := &"building.plank_wood"


func _test_tuning_save_round_trip() -> int:
	var scene := mount_main_scene()
	var map_gen := root.get_node("MapGen")
	var original_params: MapGenParams = map_gen.params
	var first_inputs := MapGenParams.make_defaults()
	first_inputs.altitude_seed = 101
	first_inputs.ensure_seeds()
	scene.world_params = first_inputs
	Tuning.reset_all()
	Tuning.set_value(MINE_WOOD, 20)
	var saved: Dictionary = scene.get_node("CanvasLayer1/InGameMenu").save_world()
	var first_path: String = saved["path"]
	await free_ui_scene(scene)

	scene = mount_main_scene()
	var second_inputs := MapGenParams.make_defaults()
	second_inputs.altitude_seed = 102
	second_inputs.ensure_seeds()
	scene.world_params = second_inputs
	var ok: bool = (
		map_gen.take_loaded_world(second_inputs) == null
		and BuildCosts.cost(BuildCosts.MINE) == 15
		and BuildCosts.cost(BuildCosts.PLANK) == 1
	)
	Tuning.set_value(MINE_WOOD, 30)
	Tuning.set_value(PLANK_WOOD, 4)
	saved = scene.get_node("CanvasLayer1/InGameMenu").save_world()
	var second_path: String = saved["path"]
	ok = ok and first_path != "" and second_path != "" and first_path != second_path

	var defaults := {}
	for entry: Dictionary in Tuning.entries_by_category()[Tuning.BUILDING]:
		if entry["key"] in [MINE_WOOD, PLANK_WOOD]:
			defaults[entry["key"]] = entry["default"]
	ok = defaults == {MINE_WOOD: 15.0, PLANK_WOOD: 1.0} and ok

	var doc: Dictionary = (
		MapSave.read_document(first_path).get("data", {}) if first_path != "" else {}
	)
	var stored: Dictionary = doc.get("world", {}).get("tuning", {})
	var first_loaded: bool = (
		first_path != ""
		and map_gen.load_map_inputs(first_path) == ""
		and map_gen.take_loaded_world(first_inputs) != null
	)
	ok = (
		first_loaded
		and stored == {"building.mine_wood": 20.0}
		and BuildCosts.cost(BuildCosts.MINE) == 20
		and BuildCosts.cost(BuildCosts.PLANK) == 1
		and ok
	)

	var second_loaded: bool = (
		second_path != ""
		and map_gen.load_map_inputs(second_path) == ""
		and map_gen.take_loaded_world(second_inputs) != null
	)
	ok = (
		second_loaded
		and BuildCosts.cost(BuildCosts.MINE) == 30
		and BuildCosts.cost(BuildCosts.PLANK) == 4
		and ok
	)

	if first_loaded:
		doc["world"]["tuning"] = {"unknown": 90, "building.mine_wood": 1000}
		var edited := FileAccess.open(first_path, FileAccess.WRITE)
		edited.store_string(JSON.stringify(doc, "", true, true))
		edited.close()
		ok = (
			map_gen.load_map_inputs(first_path) == ""
			and map_gen.take_loaded_world(first_inputs) != null
			and BuildCosts.cost(BuildCosts.MINE) == 100
			and ok
		)
	Tuning.reset_all()
	map_gen.params = original_params
	for path in [first_path, second_path]:
		if path != "":
			DirAccess.remove_absolute(path)
	await free_ui_scene(scene)
	if not ok:
		printerr("FAIL tuning save: world isolation, sparse overrides, defaults or invalid values")
	return 0 if ok else 1


func _test_tuning_save_legacy() -> int:
	var map_gen := root.get_node("MapGen")
	var original_params: MapGenParams = map_gen.params
	Tuning.set_value(MINE_WOOD, 20)
	var loaded: bool = map_gen.load_map_inputs("res://tests/fixtures/world_save_v1.json") == ""
	var ok: bool = (
		loaded
		and map_gen.take_loaded_world(map_gen.params) != null
		and BuildCosts.cost(BuildCosts.MINE) == 15
	)
	Tuning.set_value(MINE_WOOD, 20)
	ok = (
		map_gen.take_loaded_world(map_gen.params) == null
		and BuildCosts.cost(BuildCosts.MINE) == 15
		and ok
	)
	Tuning.reset_all()
	map_gen.params = original_params
	if not ok:
		printerr("FAIL tuning defaults: legacy saves and new worlds should use 15 wood")
	return 0 if ok else 1
