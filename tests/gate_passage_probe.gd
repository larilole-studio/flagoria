extends "res://tests/helpers/probe_base.gd"
## Host and opponent approach the same fixture gate using the real movement input.

const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const WorldMap := preload("res://Scripts/world/TileMap.gd")
const SIDE := 32.0

var _gate := Vector2i.MAX
var _phase := ""


func _run() -> void:
	var host := has_option("--host")
	var main := await open_game(host)
	if main == null:
		quit(1)
		return
	var map: WorldMap = main.get_node("World/worldMap")
	if host:
		var err := await host_saved_game(main, option("--save"))
		if not err.is_empty() or not _place_fixture(map):
			printerr("gate passage fixture could not start: ", err)
			quit(1)
			return
		park_mobs(main)
		host_listening()
	else:
		await join_game(main)
	if not await wait_for_state(func() -> bool: return _ready(main, map), 12000):
		finish(main, func() -> void: _report(main, map))
		return
	var player := local_player(main) as CharacterBody2D
	var center := map.to_global(map.map_to_local(_gate))
	var start := center + Vector2(0, SIDE if host else -48.0)
	player.global_position = start
	player.reset_physics_interpolation()
	_phase = "ready"
	var deadline := Time.get_ticks_msec() + 25000
	while game_active(main, deadline):
		if _phase == "ready" and FileAccess.file_exists(probe_out + ".go"):
			_phase = await _approach(player, map, center, host)
			var shot := option("--shot")
			if not shot.is_empty() and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(shot)
		if snapshot_due(main):
			_report(main, map)
		await process_frame
	finish(main, func() -> void: _report(main, map))


func _ready(main: Node, map: WorldMap) -> bool:
	if local_player(main) == null:
		return false
	for row: Array in map.free_wall_cells(true):
		if row[1] == 1 and row[2]:
			_gate = row[0]
			return true
	return false


func _place_fixture(map: WorldMap) -> bool:
	var offsets := [
		Vector2i.LEFT,
		Vector2i.RIGHT,
		Vector2i.ZERO,
		Vector2i(0, 1),
		Vector2i(0, 2),
		Vector2i(0, -1),
		Vector2i(0, -2),
		Vector2i(0, -3),
		Vector2i(-1, -1),
		Vector2i(-2, -1),
		Vector2i(-1, -2),
		Vector2i(-2, -2),
	]
	for dy in range(-24, 25):
		for dx in range(-24, 25):
			var cell: Vector2i = map.spawn_point + Vector2i(dx, dy)
			if not offsets.all(
				func(offset: Vector2i) -> bool: return map.predicted_clear(cell + offset)
			):
				continue
			(
				map
				. replace_wall_cells_from_host(
					[
						[cell + Vector2i.LEFT, 1, false, 3],
						[cell, 1, true, 3],
						[cell + Vector2i.RIGHT, 1, false, 3],
					]
				)
			)
			return true
	return false


func _approach(player: CharacterBody2D, map: TileMap, center: Vector2, host: bool) -> String:
	if host:
		var north := _gate + Vector2i.UP
		if not await cross_gate(self, map, player, _gate):
			return "owner blocked"
		var clear := await Walk.walk(self, map, player, north + Vector2i.LEFT * 2)
		return "owner crossed" if clear else "owner could not clear the approach"
	Input.action_press("ui_down")
	var stalled := await _wait_for_barrier(player, center.y)
	Input.action_release("ui_down")
	return "enemy blocked" if stalled else "enemy did not stop at gate"


static func cross_gate(
	tree: SceneTree, map: TileMap, player: CharacterBody2D, gate: Vector2i
) -> bool:
	return await Walk.walk(tree, map, player, gate + Vector2i.UP)


func _wait_for_barrier(player: CharacterBody2D, gate_y: float) -> bool:
	var still_frames := 0
	var last := player.global_position.y
	for _frame in 150:
		await physics_frame
		var y := player.global_position.y
		if y >= gate_y:
			return false
		still_frames = still_frames + 1 if absf(y - last) < 0.05 and y > gate_y - 16 else 0
		if still_frames >= 12:
			return true
		last = y
	return false


func _report(main: Node, map: WorldMap) -> void:
	var players := {}
	for child in main.get_node("World").get_children():
		if child is CharacterBody2D and str(child.name).is_valid_int():
			players[str(child.name)] = [child.global_position.x, child.global_position.y]
	var y := map.to_global(map.map_to_local(_gate)).y if _gate != Vector2i.MAX else 0.0
	write_result(
		{"phase": _phase, "gate_y": y, "players": players, "id": main.multiplayer.get_unique_id()}
	)
