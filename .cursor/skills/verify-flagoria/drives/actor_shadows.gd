## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const MEASURE_SECONDS := 4
const P95_BUDGET_MS := 0.5


func run() -> void:
	if not await start_game():
		return
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var camera := Camera2D.new()
	camera.zoom = root.get_camera_2d().zoom * 1.4
	current_scene.add_child(camera)
	camera.global_position = map.to_global(map.map_to_local(origin + Vector2i(0, 3)))
	camera.make_current()
	for x in range(-10, 11):
		for y in range(1, 10):
			map.claim_ground(origin + Vector2i(x, y), TileCatalog.GRASS_A)
	map.set_process(false)
	var shadows: Array[Sprite2D] = [hero().get_node("GroundShadow")]
	var troops: SoldierRequests = current_scene.get_node("World/Soldiers")
	for sample: Array in [[1, -6], [5, -2], [20, 2]]:
		var members: Array[Vector2i] = []
		members.resize(sample[0])
		members.fill(Vector2i.ZERO)
		var unit := troops.spawn_saved(
			{
				"name": "shadow_unit_%d" % sample[0],
				"owner": 1,
				"order": "hold",
				"pos": map.map_to_local(origin + Vector2i(sample[1], 4)),
				"members": members,
				"hp": 4 * sample[0]
			}
		)
		unit.set_physics_process(false)
		shadows.append(unit.get_node("GroundShadow"))
	var mob_spawner := current_scene.get_node("World/Mobs/MultiplayerSpawner") as MultiplayerSpawner
	var species := [MobCatalog.SLIME, MobCatalog.CRAB, MobCatalog.PIGLET, MobCatalog.SPITTER]
	for i in 36:
		var cell := origin + Vector2i(i % 12 - 5, 6 + i / 12)
		var mob := (
			mob_spawner.spawn(
				{
					"name": "shadow_mob_%d" % i,
					"type": species[i % species.size()],
					"pos": map.map_to_local(cell),
					"seed": i
				}
			)
			as Mob
		)
		mob.set_physics_process(false)
		shadows.append(mob.get_node("GroundShadow"))
	var clock := root.get_node("DayNight")
	clock.set_process(false)
	step("day")
	clock.seek_phase("day")
	await snapshot("day")
	for phase: String in ["dusk", "night"]:
		step(phase)
		clock.seek_phase(phase)
		await snapshot(phase)
	clock.seek_phase("day")
	step("profile 40 actor shadows")
	done(await _profile(shadows))


func _profile(shadows: Array[Sprite2D]) -> bool:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var samples := [[], []]
	var draws := [0, 0]
	for mode: int in [0, 1, 1, 0]:
		for shadow: Sprite2D in shadows:
			shadow.visible = mode == 1
			shadow.get_parent().set_process(false)
		await RenderingServer.frame_post_draw
		var stop := Time.get_ticks_msec() + MEASURE_SECONDS * 1000
		while Time.get_ticks_msec() < stop:
			await RenderingServer.frame_post_draw
			samples[mode].append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
		draws[mode] = RenderingServer.viewport_get_render_info(
			viewport,
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
		)
	var results: Array[float] = []
	for mode: int in [0, 1]:
		samples[mode].sort()
		var index := ceili(samples[mode].size() * 0.95) - 1
		var p95: float = samples[mode][index]
		results.append(p95)
		print("PROFILE actor_shadows=%d draws=%d render CPU p95=%.3f ms" % [mode, draws[mode], p95])
	var delta := results[1] - results[0]
	print("PROFILE actor shadow p95 delta=%.3f ms" % delta)
	return delta <= P95_BUDGET_MS
