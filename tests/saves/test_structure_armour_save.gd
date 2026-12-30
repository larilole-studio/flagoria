extends "res://tests/helpers/test_helpers.gd"

const CASTLE := Vector2i(24, -50)
const BARRACKS := Vector2i(19, -59)


func _test_structure_armour_save() -> int:
	var scene := mount_main_scene()
	var map: TileMap = scene.get_node("World/worldMap")
	map.apply_map_params(_spawn_params(11, 0.003))
	var rows := [
		["castle", 1, CASTLE, 0, 1, true, 0, 10, 1, 2],
		["barracks", 0, BARRACKS, 1, 2, false, 84, 1],
	]
	map.replace_structures(rows)
	var saved := StructureSaves.to_changes(map)
	map.replace_structures([])
	var restored := StructureSaves.restore(saved, map)
	var castle: Dictionary = map.structure_placement_at(CASTLE)
	var barracks: Dictionary = map.structure_placement_at(BARRACKS)
	var ok: bool = (
		restored == 2
		and castle.get("upgrade_level") == 10
		and CastleProgression.tier_perks(castle) == Vector2i(1, 1)
		and castle.get("hp") == 0
		and castle.get("home_owner") == 1
		and barracks.get("upgrade_level") == 1
		and barracks.get("rotation") == 1
		and barracks.get("hp") == 84
		and _shows(map, "castle_spire_3_blue.png")
		and _shows(map, "barracks_armour_neutral.png")
	)
	if not ok:
		printerr("FAIL structure armour save: restored ", restored, " ", castle, " ", barracks)
	for variant in [
		[1, 4, "castle_a_blue.png"],
		[1, 5, "castle_spire_2_blue.png"],
		[2, 5, "castle_spire_2_red.png"],
		[0, 9, "castle_spire_2_neutral.png"],
		[1, 10, "castle_spire_3_blue.png"],
		[2, 10, "castle_spire_3_red.png"],
		[0, 14, "castle_spire_3_neutral.png"],
	]:
		ok = _restores_castle(map, variant[0], variant[1], variant[2]) and ok
	scene.queue_free()
	await process_frame
	return 0 if ok else 1


func _restores_castle(map: TileMap, owner: int, level: int, sprite: String) -> bool:
	map.replace_structures([["castle", owner, CASTLE, 0, 1, false, 52, level]])
	var saved := StructureSaves.to_changes(map)
	map.replace_structures([])
	var restored := StructureSaves.restore(saved, map)
	var castle: Dictionary = map.structure_placement_at(CASTLE)
	if (
		restored != 1
		or castle.get("owner") != owner
		or castle.get("upgrade_level") != level
		or castle.get("hp") != 52
		or not _shows(map, sprite)
	):
		printerr("FAIL castle save: expected ", sprite, ", restored ", castle)
		return false
	return true


func _shows(map: TileMap, sprite: String) -> bool:
	for node in map.get_children():
		if (
			node is Sprite2D
			and node.texture != null
			and node.texture.resource_path.get_file() == sprite
		):
			return true
	return false
