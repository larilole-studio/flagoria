## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const OTHER_OWNER := 1 << 31
const BUILDINGS := ["castle", DefenseStats.WOOD, DefenseStats.LEGACY_BALLISTA, "mine", "sawmill"]
const COLUMNS := [-12, -3, 1, 5, 10]


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var center := map.local_to_map(map.to_local(hero().global_position))
	map.generate_chunk(map.map_to_local(center))
	var sessions := current_scene.get_node("PlayerSessions")
	var saved := WorldSave.new()
	saved.owner_appearances[OTHER_OWNER] = {"color": "violet", "emblem": "cross"}
	sessions.load_progress(saved)
	var camera := Camera2D.new()
	camera.zoom = Vector2(0.9, 0.9)
	current_scene.add_child(camera)
	camera.global_position = map.to_global(map.map_to_local(center) - Vector2(0, 29))
	current_scene.get_node("CanvasLayer1").hide()
	camera.make_current()
	for turns in [0, 2]:
		if not _place(map, center, turns):
			done(false)
			return
		# The first row is placed before the roster update, as on a late peer.
		if not sessions.set_appearance(1, "gold", "diamond"):
			done(false)
			return
		var clock := root.get_node("DayNight")
		clock.set_process(false)
		for phase in ["day", "night"]:
			step("compare both owners at %s, rotations %d/%d" % [phase, turns, turns + 1])
			clock.seek_phase(phase)
			var lights := clock.get_node("NightLights")
			var settled := func() -> bool:
				var is_lit: bool = lights.active_count() > 0
				return clock.phase() == phase and is_lit == (phase == "night")
			if not await wait_until(settled, 5.0):
				done(false)
				return
			await snapshot("%s-rotations-%d-%d" % [phase, turns, turns + 1])
	step("compare the roof pennants and flags at tiers two and three")
	if not _place_upgraded(map, center):
		done(false)
		return
	root.get_node("DayNight").seek_phase("day")
	camera.position.y -= 24
	await snapshot("day-upgraded-flags")
	done(true)


func _place(map: TileMap, center: Vector2i, turns: int) -> bool:
	var placements: Array = []
	for index in BUILDINGS.size():
		placements.append([BUILDINGS[index], 1, center + Vector2i(COLUMNS[index], -5), turns])
		placements.append(
			[BUILDINGS[index], OTHER_OWNER, center + Vector2i(COLUMNS[index], 3), turns + 1]
		)
	return map.replace_structures(placements) == placements.size()


func _place_upgraded(map: TileMap, center: Vector2i) -> bool:
	var placements: Array = []
	for column in 2:
		var kind: String = BUILDINGS[column]
		var upper := center + Vector2i(COLUMNS[column], -5)
		var lower := center + Vector2i(COLUMNS[column], 3)
		placements.append([kind, 1, upper, 0, 0, false, 1000, 5])
		placements.append([kind, OTHER_OWNER, lower, 0, 0, false, 1000, 10])
	return map.replace_structures(placements) == placements.size()
