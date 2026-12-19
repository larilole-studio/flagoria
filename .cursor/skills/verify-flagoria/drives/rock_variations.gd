## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const FRAME := Vector2i(19, 11)


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var rocks: Array[Vector2i] = []
	for cell in map.get_used_cells(GROUND_DECOR_LAYER):
		if map.mineable_rock(cell):
			rocks.append(cell)
	rocks.sort()

	var best_frame := Rect2i()
	var best_variants := 0
	var best_rocks := 0
	for cell in rocks:
		var frame := Rect2i(cell - FRAME / 2, FRAME)
		var variants := {}
		var count := 0
		for rock in rocks:
			if frame.has_point(rock):
				variants[map.get_cell_atlas_coords(GROUND_DECOR_LAYER, rock)] = true
				count += 1
		if (
			variants.size() > best_variants
			or (variants.size() == best_variants and count > best_rocks)
		):
			best_frame = frame
			best_variants = variants.size()
			best_rocks = count
	if best_variants < 3:
		_fail("expected at least three rock variants in one frame")
		return

	var ground_shadows := GroundShadows.for_map(map)
	var casts := ground_shadows.get_child(0) as TileMapLayer
	for rock in rocks:
		if best_frame.has_point(rock):
			var sprite := map.get_cell_atlas_coords(GROUND_DECOR_LAYER, rock)
			if casts.get_cell_atlas_coords(rock) != sprite:
				_fail("missing matching cast at %s" % rock)
				return
	var camera := Camera2D.new()
	camera.zoom = Vector2.ONE * 1.25
	current_scene.add_child(camera)
	camera.global_position = map.to_global(map.map_to_local(best_frame.get_center()))
	camera.make_current()

	var clock := root.get_node("DayNight")
	clock.set_process(false)
	if not _set_phase(clock, ground_shadows, "day", 1.0):
		return
	await snapshot("day")
	if not _set_phase(clock, ground_shadows, "night", 0.25):
		return
	await snapshot("night")
	done(true)


func _set_phase(clock: Node, ground_shadows: GroundShadows, phase: String, opacity: float) -> bool:
	step(phase)
	clock.seek_phase(phase)
	if ground_shadows.modulate.a != opacity:
		return _fail("unexpected ground shadow opacity at " + phase)
	return true
