extends "res://tests/helpers/test_helpers.gd"
## Minimap panel and the explored map.


func _test_parchment_opens_from_hud() -> int:
	print("-- test_parchment_opens_from_hud")
	var fail := 0
	var scene := await preload("res://tools/hud_layout_dump.gd").play_scene(tree)
	var hud: CanvasLayer = scene.get_node("CanvasLayer1")
	var map: ParchmentMap = hud.get_node("ParchmentMap")
	var button := hud.get_node_or_null("MapButton") as Button
	if hud.has_node("MinimapPanel") or hud.has_node("MinimapButton"):
		printerr("FAIL parchment_opens_from_hud small map found in the playing HUD")
		fail += 1
	if button != null:
		_tap_sequence(button.get_global_rect().get_center(), ["input_touch_down", "input_touch_up"])
	if not map.is_open():
		printerr("FAIL parchment_opens_from_hud Map did not open parchment")
		fail += 1
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_parchment_opens_from_hud")
	return fail


func _test_map_chart_incremental_render() -> int:
	print("-- test_map_chart_incremental_render")
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	scene.world_params = _spawn_params(42, 0.003)
	world.apply_map_params(scene.world_params)
	await process_frame
	var chart: MapChart = scene.get_node("CanvasLayer1/MapChart")
	chart.set_physics_process(false)
	var start := Vector2i(-48, -48)
	var cell := start
	chart.reveal_around(cell)
	var start_chunk := ExploredMap.chunk_of(start)
	var first_tex := chart.chunk_texture(start_chunk)
	var uploads: Array[Vector2i] = []
	first_tex.changed.connect(func(): uploads.append(start_chunk))
	var walk := Vector2i(3, 0)
	cell += walk
	chart.reveal_around(cell)
	if uploads != [start_chunk] or chart.explored.chunks() != [start_chunk]:
		printerr("FAIL map_chart_incremental_render: one-chunk reveal must upload exactly once")
		fail += 1
	uploads.clear()
	var before_revisit := chart.chunk_image(start_chunk).get_data()
	chart.reveal_around(start)
	if not uploads.is_empty() or chart.chunk_image(start_chunk).get_data() != before_revisit:
		printerr("FAIL map_chart_incremental_render: revisiting changed the image or texture")
		fail += 1
	for leg in [walk, Vector2i(0, 3), Vector2i(-2, 1), Vector2i(1, -3)]:
		for i in 25:
			chart.reveal_around(cell)
			cell += leg
	if chart.chunk_texture(start_chunk) != first_tex:
		printerr("FAIL map_chart_incremental_render: a chunk texture was replaced, not updated")
		fail += 1
	var ink := 0
	var water := 0
	for chunk in chart.explored.chunks():
		var got := chart.chunk_image(chunk)  # the headless renderer keeps no texture pixels
		var want := chart.render_chunk(chunk)
		if got.get_data() != want.get_data():
			printerr(
				"FAIL map_chart_incremental_render: chunk %s differs from a full render" % chunk
			)
			fail += 1
		for y in want.get_height():
			for x in want.get_width():
				var c := want.get_pixel(x, y)
				ink += int(c == MapChart.INK)
				water += int(c == MapChart.SKY or c == MapChart.SKY_DEEP)
	if ink == 0 or water == 0 or chart.explored.chunks().size() < 6:
		printerr(
			(
				"FAIL map_chart_incremental_render: walk too plain (%d ink, %d water px, %d chunks)"
				% [ink, water, chart.explored.chunks().size()]
			)
		)
		fail += 1
	scene.world_params.island_radius = 80
	world.apply_map_params(scene.world_params)
	chart.restore_chart({})
	chart.reveal_around(Vector2i(1013, 16))
	var offshore := Vector2i(31, 0)
	var offshore_texture := chart.chunk_texture(offshore)
	offshore_texture.changed.connect(func(): uploads.append(offshore))
	uploads.clear()
	chart.reveal_around(Vector2i(1034, 16))
	if not uploads.is_empty() or chart.chunk_texture(Vector2i(32, 0)) == null:
		printerr(
			"FAIL map_chart_incremental_render: revealing offshore water uploaded its neighbour"
		)
		fail += 1
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_map_chart_incremental_render")
	return fail


func _test_map_chart_rejoin_renders_on_demand() -> int:
	print("-- test_map_chart_rejoin_renders_on_demand")
	var scene := mount_main_scene()
	var chart: MapChart = scene.get_node("CanvasLayer1/MapChart")
	chart.set_physics_process(false)
	var full := PackedByteArray()
	full.resize(ExploredMap.CHUNK_BYTES)
	full.fill(255)
	var chunks := {}
	for x in range(-16, 16):
		chunks[Vector2i(x, -2)] = full
	var nearby := Vector2i(16, -16)
	chart.reveal_around(nearby)
	chart.restore_chart(chunks, true)
	var fail := 0
	if chart.explored.explored_count() != 33085:
		printerr("FAIL chart restore: saved or locally revealed cells were lost")
		fail += 1
	if chunks.keys().any(func(chunk): return chart.chunk_image(chunk) != null):
		printerr("FAIL chart restore: painted saved chunks before the chart requested them")
		fail += 1
	var requested := Vector2i(0, -2)
	var texture := chart.chunk_texture(requested)
	var image := chart.chunk_image(requested)
	if texture == null or image == null or image.get_pixel(0, 0).a != 1.0:
		printerr("FAIL chart restore: requested chunk did not show saved ground")
		fail += 1
	if chart.chunk_image(Vector2i(-16, -2)) != null or chart.chunk_texture(Vector2i(0, 0)) != null:
		printerr("FAIL chart restore: unrequested or unexplored ground was painted")
		fail += 1
	var local_chunk := ExploredMap.chunk_of(nearby)
	var local_texture := chart.chunk_texture(local_chunk)
	var local_image := chart.chunk_image(local_chunk)
	var edge := Vector2i(54, 32)
	if local_image == null or local_image.get_pixelv(edge).a != 0.0:
		printerr("FAIL chart restore: unrevealed ground was not transparent")
		fail += 1
	chart.reveal_around(nearby + Vector2i(2, 0))
	if (
		chart.chunk_texture(local_chunk) != local_texture
		or local_image == null
		or local_image.get_pixelv(edge).a != 1.0
	):
		printerr("FAIL chart restore: later reveal did not update the existing texture")
		fail += 1
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_map_chart_rejoin_renders_on_demand")
	return fail


func _test_explored_map() -> int:
	## Revealing marks every cell within 10 cells (Euclidean) of the hero, in
	## 32 x 32 chunks of 128-byte bitsets, across negative coordinates; a
	## second reveal at the same spot changes nothing and clear() forgets all.
	print("-- test_explored_map")
	var fail := 0
	var map := ExploredMap.new()
	var changed := map.reveal(Vector2i.ZERO)
	var want_chunks := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]
	if changed.size() != 4 or want_chunks.any(func(c): return not c in changed):
		printerr("FAIL explored_map changed chunks %s" % [changed])
		fail += 1
	if map.explored_count() != 317:  # lattice points with x^2 + y^2 <= 100
		printerr("FAIL explored_map %s cells explored, want 317" % map.explored_count())
		fail += 1
	for c in [
		[Vector2i(10, 0), true],
		[Vector2i(-10, 0), true],
		[Vector2i(8, -6), true],
		[Vector2i(-8, 7), false],
		[Vector2i(11, 0), false],
		[Vector2i(0, -11), false]
	]:
		if map.is_explored(c[0]) != c[1]:
			printerr("FAIL explored_map is_explored(%s) != %s" % c)
			fail += 1
	if (
		ExploredMap.chunk_of(Vector2i(-1, -33)) != Vector2i(-1, -2)
		or ExploredMap.chunk_of(Vector2i(31, 32)) != Vector2i(0, 1)
	):
		printerr("FAIL explored_map chunk_of")
		fail += 1
	if (
		map.chunk_bits(Vector2i.ZERO).size() != ExploredMap.CHUNK_BYTES
		or not map.chunk_bits(Vector2i(5, 5)).is_empty()
	):
		printerr("FAIL explored_map chunk_bits sizes")
		fail += 1
	var again := map.reveal(Vector2i.ZERO)
	var step := map.reveal(Vector2i(1, 0))  # only the new east edge, all at x >= 0
	if (
		not again.is_empty()
		or step.size() != 2
		or not Vector2i(0, -1) in step
		or not Vector2i(0, 0) in step
	):
		printerr("FAIL explored_map repeat reveal changed chunks")
		fail += 1
	map.clear()
	if map.explored_count() != 0 or map.is_explored(Vector2i.ZERO):
		printerr("FAIL explored_map clear")
		fail += 1
	map.reveal(Vector2i(4, -3))
	var rect := map.explored_rect()
	if rect.position != Vector2i(-6, -13) or rect.size != Vector2i(21, 21):
		printerr("FAIL explored_map explored_rect %s" % [rect])
		fail += 1
	if fail == 0:
		print("PASS test_explored_map")
	return fail


func _test_building_alert_refresh() -> int:
	print("-- test_building_alert_refresh")
	var scene := mount_main_scene()
	var alerts: BuildingAlerts = scene.get_node("CanvasLayer1/BuildingAlerts")
	for hit in 10:
		alerts.record_alert(7, Vector2i(4, -2), "barracks")
		alerts.advance(0.25)
	var ok := alerts.alert_count() == 1
	alerts.advance(4.5)
	ok = ok and alerts.alert_count() == 1
	alerts.advance(0.25)
	ok = ok and alerts.alert_count() == 0
	scene.queue_free()
	await process_frame
	if ok:
		print("PASS test_building_alert_refresh")
	else:
		printerr("FAIL building_alert_refresh: repeat hits stacked or did not refresh")
	return 0 if ok else 1


func _test_rejoin_ground_replay() -> int:
	print("-- test_rejoin_ground_replay")
	var scene := mount_main_scene()
	var world: TileMap = scene.get_node("World/worldMap")
	world.apply_map_params(_spawn_params(42, 0.003))
	var spawn: Vector2i = world.resolve_player_spawn()
	var hero := add_combat_actor(scene, world.map_to_local(spawn))
	var chart: MapChart = scene.get_node("CanvasLayer1/MapChart")
	var bits := PackedByteArray()
	bits.resize(ExploredMap.CHUNK_BYTES)
	bits.fill(255)
	var chunks := {}
	for x in range(10, 18):
		for y in range(-2, 2):
			chunks[Vector2i(x, y)] = bits
	var far := Vector2i(575, -33)
	chart.restore_rejoin_chart(chunks)
	var ok: bool = chart.explored.is_explored(far) and not world.is_drawn(far)
	if not ok:
		printerr("FAIL rejoin ground: distant tiles painted synchronously")
	else:
		chart.prepare_rejoin_spawn(hero)
		var sea: Array = world.sea_cells()
		ok = world.is_drawn(spawn) and not sea.is_empty() and not world.is_drawn(far)
		if ok:
			await physics_frame
			var point := PhysicsPointQueryParameters2D.new()
			point.collision_mask = hero.collision_mask
			point.position = world.to_global(world.map_to_local(sea[0]))
			var hits := world.get_world_2d().direct_space_state.intersect_point(point)
			ok = hits.any(func(hit: Dictionary) -> bool: return hit["collider"] == world)
		var walk := {
			Vector2i.RIGHT: "ui_right",
			Vector2i.LEFT: "ui_left",
			Vector2i.DOWN: "ui_down",
			Vector2i.UP: "ui_up",
		}
		var moved := false
		for direction: Vector2i in walk:
			if not world.is_clear_ground(spawn + direction):
				continue
			var start := hero.position
			Input.action_press(walk[direction])
			var move_deadline := Time.get_ticks_msec() + 250
			while hero.position == start and Time.get_ticks_msec() < move_deadline:
				await physics_frame
			Input.action_release(walk[direction])
			moved = hero.position != start
			break
		ok = ok and moved and not world.is_drawn(far)
		var deadline := Time.get_ticks_msec() + 20000
		var replayed := func() -> bool:
			return chunks.keys().all(
				func(chunk: Vector2i) -> bool: return world.is_drawn(chunk * 32 + Vector2i(31, 31))
			)
		while ok and not replayed.call() and Time.get_ticks_msec() < deadline:
			await process_frame
		ok = ok and replayed.call() and not world.is_drawn(Vector2i(560, 64))
		if not ok:
			printerr("FAIL rejoin ground: spawn priority or saved terrain coverage differed")
	scene.queue_free()
	await process_frame
	if ok:
		print("PASS rejoin ground replay")
	return int(not ok)
