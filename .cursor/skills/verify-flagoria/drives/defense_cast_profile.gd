## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"


func run() -> void:
	if not await start_game():
		return
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var center := map.local_to_map(map.to_local(hero().global_position))
	var origin := center + Vector2i(6, 12)
	var camera := root.get_camera_2d()
	var fixed := Camera2D.new()
	fixed.zoom = camera.zoom
	root.size = Vector2i(960, 540)
	current_scene.add_child(fixed)
	fixed.global_position = map.to_global(map.map_to_local(origin))
	fixed.make_current()
	var rows_to_restore: Array = []
	var rows := 5
	var columns := 10
	for y in range(-12, 14):
		for x in range(-24, 25):
			var cell := origin + Vector2i(x, y)
			map.claim_ground(cell, TileCatalog.GRASS_A if x < 0 else TileCatalog.SAND)
	for y in rows:
		for x in columns:
			var cell := origin + Vector2i(x * 3 - 14, y * 3 - 6)
			var kind := DefenseStats.WOOD if x % 2 == 0 else DefenseStats.LEGACY_BALLISTA
			rows_to_restore.append([kind, 1 if x % 2 == 0 else 2, cell, x % 4])
	var count: int = map.replace_structures(rows_to_restore)
	print("DEFENSES ", count, " expected ", rows * columns, " viewport ", root.size)
	if count != rows * columns:
		done(false)
		return
	map.set_process(false)
	var clock := root.get_node("DayNight")
	clock.set_process(false)
	var casts := map.get_node("GroundCasts") as Node2D
	for sample: Array in [["day", 1.0], ["dusk", 0.625], ["night", 0.25]]:
		var phase: String = sample[0]
		var opacity: float = sample[1]
		step(phase)
		clock.seek_phase(phase)
		if not await wait_until(func() -> bool: return casts.self_modulate.a == opacity, 4.0):
			done(false)
			return
		await snapshot(phase)
	clock.seek_phase("day")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	await create_timer(3.0).timeout
	var cpu := [[], []]
	var gpu := [[], []]
	var draws := [0, 0]
	var redraws := [0]
	casts.draw.connect(func() -> void: redraws[0] += 1)
	var steady_redraws := 0
	for variant in [0, 1, 1, 0]:
		casts.visible = variant == 1
		await create_timer(1.0).timeout
		var redraws_before: int = redraws[0]
		var stop := Time.get_ticks_msec() + 15000
		while Time.get_ticks_msec() < stop:
			await RenderingServer.frame_post_draw
			cpu[variant].append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
			gpu[variant].append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		steady_redraws += redraws[0] - redraws_before
		draws[variant] = RenderingServer.viewport_get_render_info(
			viewport,
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
		)
	for variant in [0, 1]:
		cpu[variant].sort()
		gpu[variant].sort()
		var n: int = cpu[variant].size()
		print(
			(
				"PROFILE variant=%d n=%d draws=%d cpu median=%.3f p95=%.3f gpu median=%.3f p95=%.3f"
				% [
					variant,
					n,
					draws[variant],
					cpu[variant][n / 2],
					cpu[variant][ceili(n * 0.95) - 1],
					gpu[variant][n / 2],
					gpu[variant][ceili(n * 0.95) - 1],
				]
			)
		)
	print("PROFILE steady cast redraws=", steady_redraws)
	done(steady_redraws == 0)
