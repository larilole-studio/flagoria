extends SceneTree
## Run headless after import: --script res://tools/bench_sprout_scheduler.gd
## Use a quiet runner and fresh XDG directories. Timing is reported in ms.

const Fixture := preload("res://tests/mechanics/trees/test_tree_sprouts.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(11)
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	scene.get_node("CanvasLayer2/MainMenu").hide()
	var world = scene.get_node("World/worldMap")
	world.set_process(false)
	var fixture := Fixture.deficit_world(world, Fixture.fort_fixture())
	if fixture.is_empty():
		printerr("bench_sprout_scheduler: could not build the seed-11 fixture")
		quit(1)
		return

	var sprouts = world.tree_sprouts()
	var label := "one post"
	for stage in 3:
		if stage == 1:
			label = "%d posts" % _crowd(world, fixture["window"])
		elif stage == 2:
			label += ", %d cuts" % _cut_around(world, fixture["anchor"], 12000)
		sprouts.clear()
		var run := _time_due(scene, world, sprouts, fixture["anchor"])
		print(
			(
				"BENCH sprouts %s: %d calls, first sprouts on call %d, slowest %s ms, %d sprouted"
				% [label, run[0].size(), run[1], run[0].slice(-5), run[2]]
			)
		)
	scene.queue_free()
	await process_frame
	quit()


func _crowd(world, window: Rect2i) -> int:
	## Test forts every 3 cells across `window` where they fit once the
	## trees and bushes on the footprint are chopped. Returns how many.
	var placed := 0
	var post := Fixture.fort_fixture()
	for y in range(window.position.y + 2, window.end.y - 6, 3):
		for x in range(window.position.x + 2, window.end.x - 6, 3):
			for c: Vector2i in StructurePlacer.footprint(post, Vector2i(x, y)):
				world.cut_grown(c)
			if world.place_structure(post, Vector2i(x, y), 1) > 0:
				placed += 1
	return placed


func _cut_around(world, centre: Vector2i, count: int) -> int:
	## Chop trees and bushes in rings around `centre` until `count` are cut.
	var cut := 0
	for r in 400:
		for k in range(-r, r + 1):
			for c: Vector2i in [Vector2i(k, -r), Vector2i(k, r), Vector2i(-r, k), Vector2i(r, k)]:
				if world.cut_grown(centre + c) != null:
					cut += 1
					if cut == count:
						return cut
	return cut


func _time_due(scene, world, sprouts, anchor: Vector2i) -> Array:
	## Run from cold counts: [call times sorted (ms),
	## call of the first sprouts or -1, cells sprouted].
	var players := []
	for at: Vector2i in [anchor, anchor + Vector2i(40, 12)]:
		players.append(load("res://Scripts/player/character_body_2d.tscn").instantiate())
		players[-1].name = str(players.size())
		players[-1].position = world.to_global(world.map_to_local(at))
	scene.get_node("World").add_child(players[0])
	world.regrow_delay = 5.0
	world.play_time = 0.0
	var cuts: Dictionary = world.cut_changes()
	var times: Array[float] = []
	var sprouted := 0
	var first_pass := -1
	for i in 260:
		if i == first_pass + 1 and first_pass >= 0:
			scene.get_node("World").add_child(players[1])
		if i == first_pass + 60 and first_pass >= 0:
			players[1].free()
		if i >= first_pass + 60 and first_pass >= 0:
			players[0].position += world.global_scale * Vector2(32, 0)
		world.play_time += 0.25
		var t0 := Time.get_ticks_usec()
		var cells: Array = sprouts.due()
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
		if not cells.is_empty():
			world.replace_cuts(cuts)
		sprouted += cells.size()
		if first_pass < 0 and not cells.is_empty():
			first_pass = i
	for p in players:
		if is_instance_valid(p):
			p.free()
	times.sort()
	return [times, first_pass, sprouted]
