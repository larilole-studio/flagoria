## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const WorldMap := preload("res://Scripts/world/TileMap.gd")

const ROOTS := [
	TileCatalog.TREE,
	TileCatalog.TREE_BUSHY,
	TileCatalog.TREE_PINE_SMALL,
	TileCatalog.TREE_PINE_BOTTOM,
	TileCatalog.TREE_BIRCH_BOTTOM,
	TileCatalog.TREE_APPLE_BOTTOM,
	TileCatalog.TREE_AUTUMN_BOTTOM,
	TileCatalog.TREE_OAK_TALL_BOTTOM,
	TileCatalog.TREE_BIG_OAK_BL,
]


func run() -> void:
	if not await start_game():
		return
	var map: WorldMap = current_scene.get_node(WORLD_MAP)
	map.regrow_delay = 0.0
	var casts := map.get_node("TreeCasts") as Node2D
	var clock := root.get_node("DayNight")
	var center := map.local_to_map(map.to_local(hero().global_position))
	map.generate_chunk(map.map_to_local(center))
	var camera := Camera2D.new()
	camera.zoom = root.get_camera_2d().zoom
	current_scene.add_child(camera)
	camera.global_position = map.to_global(map.map_to_local(center))
	camera.make_current()

	step("set up the grass and sand woodland beside a bastion and ballista")
	if not _woodland(map, center):
		_fail("expected both defenses in the woodland")
		return
	var wall_rows: Array = []
	for x in range(-10, -3):
		wall_rows.append([center + Vector2i(x, 5), 1, x == -7, 9, x < -7])
	map.replace_wall_cells_from_host(wall_rows)
	var walls := map.get_node("WallGroundCasts") as Node2D
	map.set_process(false)
	# The snapshot fixture pins the lighting to the same point in the band.
	clock.set_process(false)
	await _set_phase(clock, "day")
	var atlas := map.tile_set.get_source(TileCatalog.SOURCE_ID) as TileSetAtlasSource
	var clean := atlas.texture
	var baseline: Texture2D = null
	var before := OS.get_environment("TREE_CAST_BASE_ATLAS")
	if not before.is_empty():
		var image := Image.load_from_file(before)
		if image.is_empty():
			_fail("cannot open baseline tree atlas")
			return
		baseline = ImageTexture.create_from_image(image)
		_show_casts(casts, atlas, baseline, false)
		await process_frame
		await snapshot("before-day")
		await _set_phase(clock, "night")
		await snapshot("before-night")
		await _set_phase(clock, "day")
	_show_casts(casts, atlas, clean, true)
	await process_frame
	await process_frame
	if not await _capture_phases(casts, walls, clock):
		return
	await _set_phase(clock, "day")
	if baseline != null and not await _profile(casts, atlas, baseline, clean):
		_fail("woodland profile exceeded the frame budget or rebuilt steady-state casts")
		return

	done(await _capture_stump(map, center + Vector2i(-12, 3)))


func _capture_stump(map: WorldMap, cut: Vector2i) -> bool:
	step("swap a live tree for its stump through the map's cut path")
	if map.cut_choppable(cut) == null:
		return _fail("fixture tree was not choppable")
	await process_frame
	await process_frame
	await snapshot("after-cut")
	step("cover the stump with a barracks")
	var placements := map.structures_for_sync()
	placements.append(["barracks", 1, cut, 0])
	if map.replace_structures(placements) != placements.size() or map.has_cut(cut):
		return _fail("barracks did not replace the stump")
	await process_frame
	await process_frame
	await snapshot("after-stump-removal")
	return true


func _capture_phases(casts: Node2D, walls: Node2D, clock: Node) -> bool:
	if casts.self_modulate.a != 1.0 or walls.self_modulate.a != 1.0:
		_fail("daytime tree casts were dimmed")
		return false
	await snapshot("after-day")
	if not await _steady(casts):
		return false
	for phase: String in ["dusk", "night", "dawn"]:
		step(phase)
		await _set_phase(clock, phase)
		var expected := 0.25 if phase == "night" else 0.625
		if not await wait_until(
			func() -> bool:
				return casts.self_modulate.a == expected and walls.self_modulate.a == expected,
			3.0
		):
			_fail("tree casts did not settle at " + phase)
			return false
		await snapshot("after-" + phase)
		if phase == "night" and not await _steady(casts):
			return false
	return true


func _set_phase(clock: Node, phase: String) -> void:
	clock.seek_phase(phase)
	var lights: Node = clock.get_node("NightLights")
	if not await wait_until(
		func() -> bool: return (lights.active_count() > 0) == (phase != "day"), 3.0
	):
		_fail("lights did not settle for " + phase)
	await process_frame


func _steady(casts: Node2D) -> bool:
	var draws := [0]
	var count := func() -> void: draws[0] += 1
	casts.draw.connect(count)
	await create_timer(0.55).timeout
	casts.draw.disconnect(count)
	return draws[0] == 0 or _fail("tree casts redrew during a steady hold")


func _woodland(map: WorldMap, center: Vector2i) -> bool:
	for y in range(-15, 16):
		for x in range(-24, 25):
			var cell := center + Vector2i(x, y)
			map.claim_ground(cell, TileCatalog.GRASS_A if y < 0 else TileCatalog.SAND)
			map.erase_cell(1, cell)
			map.erase_cell(2, cell)
	for y in [-9, -5, -1, 3, 7, 11]:
		for i in ROOTS.size():
			var cell := center + Vector2i((i - 4) * 4, y)
			var atlas: Vector2i = ROOTS[i]
			map.set_cell(1, cell, TileCatalog.SOURCE_ID, atlas)
			if i >= 3:
				map.set_cell(1, cell + Vector2i.UP, TileCatalog.SOURCE_ID, atlas + Vector2i.UP)
			if atlas == TileCatalog.TREE_BIG_OAK_BL:
				map.set_cell(
					1, cell + Vector2i.RIGHT, TileCatalog.SOURCE_ID, TileCatalog.TREE_BIG_OAK_BR
				)
				map.set_cell(
					1, cell + Vector2i(1, -1), TileCatalog.SOURCE_ID, TileCatalog.TREE_BIG_OAK_TR
				)
	var defenses := (
		map
		. replace_structures(
			[
				[DefenseStats.WOOD, 1, center + Vector2i(-1, -4), 0],
				[DefenseStats.LEGACY_BALLISTA, 1, center + Vector2i(5, 3), 0],
			]
		)
	)
	var edge := center + Vector2i(0, 7)
	for x in range(-2, 3):
		var sea := edge + Vector2i(x, 1)
		map.erase_cell(0, sea)
		map.set_cell(SkyIslands.SEA_LAYER, sea, TileCatalog.SOURCE_ID, TileCatalog.WATER)
	map.ground_changed.emit(Rect2i(center - Vector2i(24, 15), Vector2i(49, 31)))
	return defenses == 2


func _show_casts(
	casts: Node2D, atlas: TileSetAtlasSource, texture: Texture2D, enabled: bool
) -> void:
	casts.visible = enabled
	casts.set_process(enabled)
	atlas.texture = texture


func _profile(
	casts: Node2D, atlas: TileSetAtlasSource, baseline: Texture2D, clean: Texture2D
) -> bool:
	step("profile the same fixed camera for 30 seconds per mode")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var frames := [[], []]
	var cpu := [[], []]
	var gpu := [[], []]
	var draws := [0, 0]
	var redraws := [0]
	casts.draw.connect(func() -> void: redraws[0] += 1)
	var steady_redraws := 0
	for variant in [0, 1, 1, 0]:
		_show_casts(casts, atlas, clean if variant == 1 else baseline, variant == 1)
		await create_timer(1.0).timeout
		var previous := Time.get_ticks_usec()
		var stop := previous + 15000000
		var redraws_before: int = redraws[0]
		while previous < stop:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			frames[variant].append((now - previous) / 1000.0)
			cpu[variant].append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
			gpu[variant].append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			previous = now
		steady_redraws += redraws[0] - redraws_before
		draws[variant] = RenderingServer.viewport_get_render_info(
			viewport,
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
		)
	for variant in [0, 1]:
		print(
			(
				"PROFILE variant=%d n=%d draws=%d frame p95=%.3f ms cpu p95=%.3f ms gpu p95=%.3f ms"
				% [
					variant,
					frames[variant].size(),
					draws[variant],
					_p95(frames[variant]),
					_p95(cpu[variant]),
					_p95(gpu[variant])
				]
			)
		)
	var delta := _p95(frames[1]) - _p95(frames[0])
	print(
		(
			"PROFILE viewport=%s frame p95 delta=%.3f ms steady cast redraws=%d"
			% [root.size, delta, steady_redraws]
		)
	)
	_show_casts(casts, atlas, clean, true)
	return steady_redraws == 0 and delta <= 0.5


func _p95(samples: Array) -> float:
	samples.sort()
	return samples[ceili(samples.size() * 0.95) - 1]
