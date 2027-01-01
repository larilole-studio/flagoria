extends "res://tests/helpers/test_helpers.gd"
## Chunk painting and both plant checks share one elapsed-time schedule.

const WorldChunks := preload("res://Scripts/world/world_chunks.gd")


class ObservedMap:
	extends "res://Scripts/world/TileMap.gd"
	var refreshes := 0
	var regrow_checks := 0

	func generate_chunk(_position) -> void:
		refreshes += 1

	func regrow_due() -> int:
		regrow_checks += 1
		return 0


class ObservedSprouts:
	extends TreeSprouts
	var checks := 0

	func due() -> Array[Vector2i]:
		checks += 1
		return []


func _test_chunk_refresh_frames() -> int:
	await process_frame
	var scene := Node.new()
	scene.name = "Flagoria"
	var world := Node2D.new()
	world.name = "World"
	scene.add_child(world)
	var player := Node2D.new()
	player.name = "1"
	world.add_child(player)
	root.add_child(scene)
	var fail := 0
	for fps in [30, 45, 145]:
		fail += _check_refresh_cadence(world, fps, 15, 6)
	fail += _check_refresh_cadence(world, 145, 4, 22)
	scene.free()
	return fail


func _check_refresh_cadence(parent: Node, fps: int, ticks: int, expected: int) -> int:
	var map := ObservedMap.new()
	parent.add_child(map)
	map.set_process(false)
	var params = _pre_biome_defaults()
	params.chunk_refresh_frames = ticks
	map.apply_map_params(params)
	map.player_spawned = true
	var sprouts := ObservedSprouts.new(map)
	map.tree_cuts.sprouts.passes = null
	sprouts.passes = null
	map.tree_cuts.sprouts = sprouts
	for frame in fps * 2:
		WorldChunks.refresh(map, 1.0 / fps)
	var actual := Vector3i(map.refreshes, map.regrow_checks, sprouts.checks)
	var elapsed := map.play_time
	map.free()
	var label := "chunk_refresh_frames=%d at %d FPS" % [ticks, fps]
	if actual != Vector3i(expected, expected, expected) or not is_equal_approx(elapsed, 2.0):
		printerr(
			(
				"FAIL %s: got %s at %.6f s, expected %d each at 2 s"
				% [label, actual, elapsed, expected]
			)
		)
		return 1
	print("PASS %s: %d chunk, regrowth and sprout checks in 2 s" % [label, expected])
	return 0
