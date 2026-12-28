## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var center := map.local_to_map(map.to_local(hero().global_position))
	if not await wait_until(func() -> bool: return map.get_cell_source_id(0, center) >= 0, 10.0):
		done(false)
		return

	step("stage the three sawmill and stone mine tiers in parallel rows")
	var rows: Array = []
	for row in 3:
		var y := 4 * row - 5
		rows.append(["sawmill", 1, center + Vector2i(-4, y), 0, 0, false, 100, row * 5])
		rows.append(["mine", 1, center + Vector2i(6, y), 0, 0, false, 100, row * 5])
	if map.replace_structures(rows) != rows.size():
		printerr("wheelhouse: could not place the six producers")
		done(false)
		return

	for placement: Array in rows:
		var entry: Dictionary = map.structure_placement_at(placement[2])
		if entry.get("upgrade_level", 0) != placement[7]:
			printerr("wheelhouse: incorrect level at ", placement[2])
			done(false)
			return
	await snapshot("wheelhouse-tiers")
	done(true)
