## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const VISITOR := 1 << 31  # Saved owner, independent of the current peer IDs.


func run() -> void:
	if not await start_game():
		return
	var map: WorldMap = current_scene.get_node(WORLD_MAP)
	var cities: Cities = current_scene.get_node("World/Cities")
	var sessions := current_scene.get_node("PlayerSessions")
	var clock := root.get_node("DayNight")
	for row: Array in map.structures_for_sync(true):
		if row[0] != "castle" or not row[5]:
			continue
		# Fixture: two tower cities backed by touching barracks.
		var left: Vector2i = row[2] + Vector2i(-6, 3)
		var right := left + Vector2i(9, 0)
		var save := WorldSave.new()
		save.owner_appearances[VISITOR] = {"color": "teal", "emblem": "cross"}
		sessions.load_progress(save)
		step("join-rows")
		clock.seek_phase("day")
		var plots := [
			["tower_wood", 1, left + Vector2i(0, -2), 0, 1],
			["tower_wood", VISITOR, right + Vector2i(0, -2), 0, 2],
			["barracks", 1, left + Vector2i(2, -7), 0, 3],
			["barracks", VISITOR, right + Vector2i(-2, -7), 0, 4],
		]
		cities.on_world_cleared()
		map.replace_structures(plots)
		map.replace_wall_cells_from_host(_ring(left, 1, -1) + _ring(right, VISITOR, 1))
		var both_owned := func() -> bool:
			return cities.owner_of(1) == 1 and cities.owner_of(2) == VISITOR
		if not await wait_until(both_owned, 3.0):
			break
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
		await snapshot("join-rows")
		step("roster-day")
		if not sessions.set_appearance(1, "gold", "diamond"):
			break
		await snapshot("roster-day")
		step("reload-day")
		var rows := map.structures_for_sync(true)
		var walls := map.free_wall_cells(true)
		sessions.capture_save(save)
		sessions.load_progress(null)
		cities.on_world_cleared()
		map.replace_wall_cells_from_host([])
		sessions.load_progress(save)
		map.replace_structures(rows)
		map.replace_wall_cells_from_host(walls)
		cities.refresh_after_structure_restore()
		if not both_owned.call():
			break
		if not map.has_node("StoneAbutments"):
			break
		var stone_gate: Vector2i = TileCatalog.TILES["WALL_BANDED_GATE_H"]["atlas"]
		for gate in [left, right]:
			if map.get_cell_atlas_coords(1, gate) != stone_gate:
				printerr("city_wall_trim: lost gate at ", gate)
				done(false)
				return
		await snapshot("reload-day")
		step("reload-night")
		clock.seek_phase("night")
		await snapshot("reload-night")
		done(true)
		return
	printerr("city_wall_trim: could not restore both touching city rings")
	done(false)


func _ring(gate: Vector2i, owner: int, outward: int) -> Array:
	# The two barracks fronts close the inner halves of the rear walls.
	var walls := []
	for x in range(-4, 5):
		walls.append([gate + Vector2i(x, 0), owner, x == 0, WallBuilder.STONE_HP, true])
		if x * outward > 0:
			walls.append([gate + Vector2i(x, -7), owner, false, WallBuilder.STONE_HP, true])
	for y in range(-6, 0):
		for x in [-4, 4]:
			walls.append([gate + Vector2i(x, y), owner, false, WallBuilder.STONE_HP, true])
	return walls
