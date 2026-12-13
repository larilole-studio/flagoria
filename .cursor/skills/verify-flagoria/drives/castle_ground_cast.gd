## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"


func run() -> void:
	var profiling := OS.has_environment("FLAGORIA_CASTLE_CAST_PROFILE")
	if profiling:
		root.size = Vector2i(960, 540)
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var center := map.local_to_map(map.to_local(hero().global_position))
	if not await wait_until(func() -> bool: return map.get_cell_source_id(0, center) >= 0, 10.0):
		done(false)
		return
	var rows: Array = []
	var count := 2 if profiling else 4
	for slot in count:
		var at := center + Vector2i(-12 + slot * 8, -1)
		var turns := 0 if profiling else slot
		if profiling:
			at = center + Vector2i(-6 + slot * 12, -1)
		rows.append(["castle", 1 + slot % 2, at, turns])
	if map.replace_structures(rows) != count:
		done(false)
		return
	var west := center + Vector2i(-6 if profiling else -12, -6)
	map.replace_wall_cells_from_host([west, west + Vector2i.UP, west + Vector2i.UP * 2])
	if profiling:
		done(await _profile(map))
		return
	step("compare both team plinths at all four rotations")
	var cast := map.get_node("CastleGroundCasts") as Node2D
	cast.hide()
	await snapshot("castle-before")
	cast.show()
	await snapshot("castle-plinths")
	done(true)


func _profile(map: TileMap) -> bool:
	step("profile 30 seconds per variant at a fixed camera")
	var cast := map.get_node("CastleGroundCasts") as Node2D
	if cast == null:
		return false
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	current_scene.get_node("World/TowerCapture").set_physics_process(false)
	var samples := [[], []]
	var cpu := [[], []]
	var gpu := [[], []]
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var redraws := [0]
	cast.draw.connect(func() -> void: redraws[0] += 1)
	var steady_redraws := 0
	for variant: int in [0, 1, 1, 0]:
		cast.visible = variant == 1
		await create_timer(1.0).timeout
		var redraws_before: int = redraws[0]
		var last := Time.get_ticks_usec()
		var until := last + 15000000
		while last < until:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			samples[variant].append((now - last) / 1000.0)
			cpu[variant].append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
			gpu[variant].append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			last = now
		steady_redraws += redraws[0] - redraws_before
	var p95: Array[float] = [_p95(samples[0]), _p95(samples[1])]
	print("PROFILE CPU p95 before=%.3f ms after=%.3f ms" % [_p95(cpu[0]), _p95(cpu[1])])
	print("PROFILE GPU p95 before=%.3f ms after=%.3f ms" % [_p95(gpu[0]), _p95(gpu[1])])
	var delta := p95[1] - p95[0]
	print(
		(
			"PROFILE n=%d/%d frame p95 before=%.3f ms after=%.3f ms delta=%.3f ms steady redraws=%d"
			% [samples[0].size(), samples[1].size(), p95[0], p95[1], delta, steady_redraws]
		)
	)
	return delta <= 0.5 and steady_redraws == 0


func _p95(samples: Array) -> float:
	samples.sort()
	return samples[ceili(samples.size() * 0.95) - 1]
