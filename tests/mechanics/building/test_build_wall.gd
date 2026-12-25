extends "res://tests/helpers/test_helpers.gd"
## Interact-mode Wall picker, tip chain and preview (#276).


func _clear_wall_run(world, count: int = 4) -> Array[Vector2i]:
	## Clear land run of `count` cells that 4-touches a seeded support wall
	## (first block must touch tower/castle/wall — design decision for #276).
	for seed_value in [11, 42, 99, 7, 1, 3, 5, 13, 17]:
		world.apply_map_params(_spawn_params(seed_value, 0.0))
		world.generate_chunk(Vector2(0, 0))
		for cell: Vector2i in world.get_used_cells(0):
			var run: Array[Vector2i] = []
			for i in range(count + 1):
				var c: Vector2i = cell + Vector2i(i, 0)
				if (
					world.get_cell_source_id(0, c) == -1
					or not world.predicted_clear(c)
					or world.has_wall(c)
					or world._structures.has_cell(c)
				):
					break
				run.append(c)
			if run.size() == count + 1:
				var support: Array[Vector2i] = [run[0]]
				if not world.place_wall_cells(support):
					continue
				var out: Array[Vector2i] = []
				for i in range(1, run.size()):
					out.append(run[i])
				return out
	return []


func _boot_wall_scene() -> Dictionary:
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var menu: Node = scene.get_node("CanvasLayer2/MainMenu")
	menu.hide()
	menu.set_process_unhandled_input(false)
	scene.get_node("CanvasLayer1").show()
	var world = scene.get_node("World/worldMap")
	var run := _clear_wall_run(world, 4)
	await process_frame
	var interaction: Interaction = scene.get_node("World/Interaction")
	var inventory: Inventory = scene.get_node("Inventory")
	var player = load("res://Scripts/player/character_body_2d.tscn").instantiate()
	player.name = str(scene.multiplayer.get_unique_id())
	var place_cell: Vector2i = run[0] if not run.is_empty() else Vector2i(10, 10)
	var stand: Vector2 = world.to_global(world.map_to_local(place_cell + Vector2i(0, 2)))
	player.position = stand
	# Body collision off: a support wall's physics box can shove the hero onto
	# the first build cell during the boot frame (flake alone and on CI).
	var body: CollisionShape2D = player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if body:
		body.disabled = true
	player.set_physics_process(false)
	scene.get_node("World").add_child(player)
	interaction.bind(player)
	await process_frame
	player.position = stand
	return {
		"scene": scene,
		"world": world,
		"interaction": interaction,
		"inventory": inventory,
		"player": player,
		"run": run,
	}


func _cell_vp(interaction: Interaction, world, cell: Vector2i) -> Vector2:
	return interaction.get_canvas_transform() * world.to_global(world.map_to_local(cell))


func _test_build_wall_segment_tip_and_gap() -> int:
	## wall_segment: a single target must 4-touch the tip; drag is
	## H/V from the tip neighbour; gap and diagonal return empty. Time cost:
	## under 0.05 s in tools/verify.sh (~1.8 s alone with
	## --only=build_wall_segment_tip_and_gap).
	print("-- test_build_wall_segment_tip_and_gap")
	var fail := 0
	var tip := Vector2i(10, 10)
	# With tip: adjacent tap.
	var adj: Array[Vector2i] = BuildToolRow.wall_segment(
		tip, tip + Vector2i.RIGHT, tip + Vector2i.RIGHT
	)
	if adj != [tip + Vector2i.RIGHT]:
		printerr("FAIL build_wall_segment_tip_and_gap: adj tap got %s" % [adj])
		fail += 1
	# Gap (two cells away).
	var gap: Array[Vector2i] = BuildToolRow.wall_segment(
		tip, tip + Vector2i(2, 0), tip + Vector2i(2, 0)
	)
	if not gap.is_empty():
		printerr("FAIL build_wall_segment_tip_and_gap: gap got %s" % [gap])
		fail += 1
	# Diagonal tap.
	var diag: Array[Vector2i] = BuildToolRow.wall_segment(
		tip, tip + Vector2i(1, 1), tip + Vector2i(1, 1)
	)
	if not diag.is_empty():
		printerr("FAIL build_wall_segment_tip_and_gap: diag got %s" % [diag])
		fail += 1
	# Drag from tip eastward: starts on tip+RIGHT through end.
	var drag: Array[Vector2i] = BuildToolRow.wall_segment(
		tip, tip + Vector2i.RIGHT, tip + Vector2i(3, 0)
	)
	if drag.size() != 3 or drag[0] != tip + Vector2i.RIGHT or drag[2] != tip + Vector2i(3, 0):
		printerr("FAIL build_wall_segment_tip_and_gap: tip drag got %s" % [drag])
		fail += 1
	if fail == 0:
		print("PASS test_build_wall_segment_tip_and_gap")
	return fail


func _test_build_wall_preview_matches_commit() -> int:
	## Green cells and cost match what commit places; tip advances; leaving
	## the Wall tool clears the tip; gap shows not adjacent and spends nothing.
	## Time cost: about 0.6 s in tools/verify.sh (~2.3 s alone with
	## --only=build_wall_preview_matches_commit).
	print("-- test_build_wall_preview_matches_commit")
	var fail := 0
	var ctx := await _boot_wall_scene()
	var run: Array[Vector2i] = ctx["run"]
	if run.size() < 4:
		printerr("FAIL build_wall_preview_matches_commit: no clear run")
		ctx["scene"].queue_free()
		await process_frame
		return 1
	var interaction: Interaction = ctx["interaction"]
	var inventory: Inventory = ctx["inventory"]
	var world = ctx["world"]
	inventory.add(Inventory.WOOD, 30)
	interaction.set_mode(Interaction.Mode.INTERACT)
	interaction.build.set_tool(BuildPlacement.Tool.WALL)
	var vp0 := _cell_vp(interaction, world, run[0])
	interaction.build.update_preview(vp0, vp0)
	if (
		interaction.build.cells != [run[0]]
		or not interaction.build.cell_ok.all(func(ok: bool) -> bool: return ok)
		or interaction.build.cost != 3
		or not interaction.build.reasons.is_empty()
	):
		printerr(
			(
				"FAIL build_wall_preview_matches_commit: first preview cells %s ok %s cost %d reasons %s"
				% [
					interaction.build.cells,
					interaction.build.cell_ok,
					interaction.build.cost,
					interaction.build.reasons
				]
			)
		)
		fail += 1
	var wood_before := inventory.count_of(Inventory.WOOD)
	if not interaction.build.wall.place_starter():
		printerr("FAIL build_wall_preview_matches_commit: first commit false")
		fail += 1
	if not world.has_wall(run[0]) or inventory.count_of(Inventory.WOOD) != wood_before - 3:
		printerr(
			(
				"FAIL build_wall_preview_matches_commit: after first wall %s wood %d"
				% [world.has_wall(run[0]), inventory.count_of(Inventory.WOOD)]
			)
		)
		fail += 1
	interaction.build.wall.start_extension()
	if not interaction.build.wall.extending():
		printerr("FAIL build_wall_preview_matches_commit: accepted starter did not enable Extend")
		fail += 1
	# Chain: drag run[1]..run[3] next to tip.
	var viewport := interaction.get_viewport()
	var point := viewport.get_visible_rect().get_center() + Vector2(0, -60)
	var delta := _cell_vp(interaction, world, run[3]) - vp0
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.position = point
	viewport.push_input(press, true)
	var drag := InputEventScreenDrag.new()
	drag.position = point + delta
	drag.relative = delta
	viewport.push_input(drag, true)
	if (
		interaction.build.cells.size() != 3
		or interaction.build.cost != 9
		or not interaction.build.cell_ok.all(func(ok: bool) -> bool: return ok)
	):
		printerr(
			(
				"FAIL build_wall_preview_matches_commit: chain preview cells %s ok %s cost %d"
				% [interaction.build.cells, interaction.build.cell_ok, interaction.build.cost]
			)
		)
		fail += 1
	wood_before = inventory.count_of(Inventory.WOOD)
	var release := InputEventScreenTouch.new()
	release.position = drag.position
	viewport.push_input(release, true)
	if (
		not [run[1], run[2], run[3]].all(func(c: Vector2i) -> bool: return world.has_wall(c))
		or inventory.count_of(Inventory.WOOD) != wood_before - 9
	):
		printerr(
			(
				"FAIL build_wall_preview_matches_commit: after chain wood %d"
				% inventory.count_of(Inventory.WOOD)
			)
		)
		fail += 1
	# Gap off tip: empty segment, not adjacent, no spend.
	var far := run[3] + Vector2i(2, 0)
	var vpf := _cell_vp(interaction, world, far)
	wood_before = inventory.count_of(Inventory.WOOD)
	interaction.build.update_preview(vpf, vpf)
	if (
		interaction.build.cells != [far]
		or interaction.build.cell_ok != [false]
		or "not adjacent" not in interaction.build.reasons
		or interaction.build.cost != 0
	):
		printerr(
			(
				"FAIL build_wall_preview_matches_commit: gap cells %s ok %s reasons %s cost %d"
				% [
					interaction.build.cells,
					interaction.build.cell_ok,
					interaction.build.reasons,
					interaction.build.cost
				]
			)
		)
		fail += 1
	if interaction.build.commit() or inventory.count_of(Inventory.WOOD) != wood_before:
		printerr("FAIL build_wall_preview_matches_commit: gap spent wood")
		fail += 1
	# Leaving Wall clears tip.
	interaction.build.set_tool(BuildPlacement.Tool.CUT)
	if interaction.build.wall.extending():
		printerr("FAIL build_wall_preview_matches_commit: tip survived leave")
		fail += 1
	ctx["scene"].queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_build_wall_preview_matches_commit")
	return fail


func _test_build_wall_first_must_touch_structure() -> int:
	## First wall block must 4-touch an existing tower, castle or wall;
	## otherwise preview shows not adjacent, commit spends nothing (design decision for #276). Time cost: about 0.5 s in tools/verify.sh (~2.2 s
	## alone with --only=build_wall_first_must_touch_structure).
	print("-- test_build_wall_first_must_touch_structure")
	var fail := 0
	var ctx := await _boot_wall_scene()
	var world = ctx["world"]
	var interaction: Interaction = ctx["interaction"]
	var inventory: Inventory = ctx["inventory"]
	var run: Array[Vector2i] = ctx["run"]
	inventory.add(Inventory.WOOD, 30)
	interaction.set_mode(Interaction.Mode.INTERACT)
	interaction.build.set_tool(BuildPlacement.Tool.WALL)
	# Floating cell: leave Wall tip clear, tap a clear cell that does not
	# 4-touch any wall/structure (far from the seeded support + run).
	var floating := Vector2i(1 << 18, 1 << 18)
	for cell: Vector2i in world.get_used_cells(0):
		if (
			not world.predicted_clear(cell)
			or world.has_wall(cell)
			or world._structures.has_cell(cell)
		):
			continue
		var touches := false
		for n in [
			cell + Vector2i.LEFT, cell + Vector2i.RIGHT, cell + Vector2i.UP, cell + Vector2i.DOWN
		]:
			if world.has_wall(n) or world._structures.has_cell(n):
				touches = true
				break
		if touches:
			continue
		# Keep the player in reach of this cell.
		ctx["player"].position = world.to_global(world.map_to_local(cell + Vector2i(0, 1)))
		await process_frame
		if not interaction.in_reach(cell):
			continue
		floating = cell
		break
	if floating.x == 1 << 18:
		printerr("FAIL build_wall_first_must_touch_structure: no floating land cell")
		fail += 1
	else:
		var vpf := _cell_vp(interaction, world, floating)
		var wood_before := inventory.count_of(Inventory.WOOD)
		interaction.build.update_preview(vpf, vpf)
		if (
			"not adjacent" not in interaction.build.reasons
			or interaction.build.cost != 0
			or interaction.build.wall.place_starter()
			or inventory.count_of(Inventory.WOOD) != wood_before
			or world.has_wall(floating)
		):
			printerr(
				(
					"FAIL build_wall_first_must_touch_structure: floating cells %s ok %s reasons %s cost %d wood %d"
					% [
						interaction.build.cells,
						interaction.build.cell_ok,
						interaction.build.reasons,
						interaction.build.cost,
						inventory.count_of(Inventory.WOOD)
					]
				)
			)
			fail += 1
	# Supported first block (run[0] 4-touches seeded wall) still places.
	if run.is_empty():
		printerr("FAIL build_wall_first_must_touch_structure: no supported run")
		fail += 1
	else:
		ctx["player"].position = world.to_global(world.map_to_local(run[0] + Vector2i(0, 2)))
		await process_frame
		var vp0 := _cell_vp(interaction, world, run[0])
		var wood_before := inventory.count_of(Inventory.WOOD)
		interaction.build.update_preview(vp0, vp0)
		if (
			interaction.build.cells != [run[0]]
			or interaction.build.cost != 3
			or not interaction.build.reasons.is_empty()
			or not interaction.build.wall.place_starter()
			or not world.has_wall(run[0])
			or inventory.count_of(Inventory.WOOD) != wood_before - 3
		):
			printerr(
				(
					"FAIL build_wall_first_must_touch_structure: supported first cells %s cost %d reasons %s"
					% [interaction.build.cells, interaction.build.cost, interaction.build.reasons]
				)
			)
			fail += 1
	ctx["scene"].queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_build_wall_first_must_touch_structure")
	return fail


func _test_wall_gate_pointer_gestures() -> int:
	const HudLayoutDump := preload("res://tools/hud_layout_dump.gd")
	var setup := await _boot_wall_scene()
	var scene: Node = setup.scene
	var map: TileMap = setup.world
	var interaction: Interaction = setup.interaction
	var run: Array[Vector2i] = setup.run
	var failures := 0
	if run.is_empty() or not map.place_wall_cells(run.slice(0, 1), 1):
		printerr("FAIL wall_gate_pointer_gestures: could not place the owned wall")
		failures += 1
	else:
		var cell := run[0]
		var viewport := scene.get_viewport()
		var at := _cell_vp(interaction, map, cell)
		interaction.set_mode(Interaction.Mode.COMBAT)
		_send_wall_tap(viewport, at, false)
		if map.wall_state(cell).get("gate") != false:
			printerr("FAIL wall_gate_pointer_gestures: a combat single tap changed the wall")
			failures += 1
		_send_wall_tap(viewport, at, true)
		if map.wall_state(cell).get("gate") != true:
			printerr(
				"FAIL wall_gate_pointer_gestures: normal play double-tap did not create a gate"
			)
			failures += 1
		interaction.set_mode(Interaction.Mode.INTERACT)
		for tap in [false, true]:
			_send_wall_tap(viewport, at, tap)
		if map.wall_state(cell).get("gate") != false:
			printerr("FAIL wall_gate_pointer_gestures: double-tap did not restore the wall")
			failures += 1
		interaction.set_mode(Interaction.Mode.COMBAT)
		var popup: WorldTooltip = scene.get_node("CanvasLayer1/WallUpgrade")
		var old_size := root.size
		for size in [
			Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(960, 540), Vector2i(1080, 1920)
		]:
			await HudLayoutDump.resize(tree, size)
			_send_wall_tap(viewport, _cell_vp(interaction, map, cell), false)
			await process_frame
			await process_frame
			if not (
				preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
				. check(tree, popup, 1)
			):
				printerr("FAIL wall upgrade popup bounds at ", size)
				failures += 1
		await HudLayoutDump.resize(tree, old_size)
	scene.queue_free()
	await process_frame
	return failures


func _send_wall_tap(viewport: Viewport, at: Vector2, double_tap: bool) -> void:
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = at
		touch.pressed = pressed
		touch.double_tap = double_tap and pressed
		viewport.push_input(touch, true)
