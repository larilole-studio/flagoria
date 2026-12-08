## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const COUNTS := Vector2i(10, 10)
const SAMPLE_MSEC := 15000


func run() -> void:
	if not await start_game():
		return
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var spawn: Vector2i = map.spawn_point
	var origin := spawn + Vector2i(0, 20)
	var camera := Camera2D.new()
	camera.zoom = root.get_camera_2d().zoom
	current_scene.add_child(camera)
	camera.global_position = map.to_global(map.map_to_local(origin))
	camera.make_current()

	for y in range(-10, 11):
		for x in range(-9, 10):
			map.claim_ground(origin + Vector2i(x, y), TileCatalog.GRASS_A)
	var cells: Array[Vector2i] = []
	for y in COUNTS.y:
		for x in COUNTS.x:
			cells.append(origin + Vector2i(x - 5, y + floori(y / 2.0) - 7))
	if not map.place_wall_cells(cells, 1):
		printerr("wall_cast_profile: failed to place 100 walls")
		done(false)
		return
	var casts := map.get_node_or_null("WallGroundCasts") as Node2D
	if casts == null:
		printerr("wall_cast_profile: no wall cast canvas")
		done(false)
		return

	step("profile 100 walls at the default camera zoom")
	await process_frame
	var view := root.get_visible_rect()
	var canvas := map.get_global_transform_with_canvas()
	for cell: Vector2i in cells:
		if (
			map.get_cell_source_id(FOLIAGE_LAYER, cell) == -1
			or not view.has_point(canvas * map.map_to_local(cell))
		):
			printerr("wall_cast_profile: wall outside the rendered view at ", cell)
			done(false)
			return
	print("PROFILE walls=%d zoom=%s window=%s" % [cells.size(), camera.zoom, root.size])
	casts.hide()
	await snapshot("100-walls-before")
	casts.show()
	await snapshot("100-walls-after")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var samples := [[[], []], [[], []]]
	var draws := [0, 0]
	var redraws := [0]
	casts.draw.connect(func() -> void: redraws[0] += 1)
	var steady_redraws := 0
	# Interleave variants to reduce warm-up and drift across the 30 s samples.
	for variant: int in [0, 1, 1, 0]:
		casts.visible = variant == 1
		await create_timer(2.0).timeout
		var initial_redraws: int = redraws[0]
		var until := Time.get_ticks_msec() + SAMPLE_MSEC
		while Time.get_ticks_msec() < until:
			await RenderingServer.frame_post_draw
			samples[variant][0].append(
				RenderingServer.viewport_get_measured_render_time_cpu(viewport)
			)
			samples[variant][1].append(
				RenderingServer.viewport_get_measured_render_time_gpu(viewport)
			)
		steady_redraws += redraws[0] - initial_redraws
		draws[variant] = RenderingServer.viewport_get_render_info(
			viewport,
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
		)

	for variant: int in [0, 1]:
		print("PROFILE cast=%d canvas_draws=%d" % [variant, draws[variant]])
		for metric in 2:
			var times: Array = samples[variant][metric]
			times.sort()
			print(
				(
					"PROFILE %s n=%d median=%.3f p95=%.3f ms"
					% [
						["cpu", "gpu"][metric],
						times.size(),
						times[times.size() / 2],
						_p95(times),
					]
				)
			)
	var within_budget := true
	for metric in 2:
		var delta := _p95(samples[1][metric]) - _p95(samples[0][metric])
		print("PROFILE %s p95 delta=%.3f ms" % [["cpu", "gpu"][metric], delta])
		within_budget = within_budget and delta <= 0.5
	print("PROFILE steady wall cast redraws=", steady_redraws)
	done(steady_redraws == 0 and within_budget)


func _p95(samples: Array) -> float:
	return samples[ceili(samples.size() * 0.95) - 1]
