## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const KINDS := ["mine", "sawmill"]
const MAIN_MENU_BUTTON := "CanvasLayer1/InGameMenu/Pause/Panel/Margin/VBox/MainMenu"


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var center := map.local_to_map(map.to_local(hero().global_position))
	if not await wait_until(func() -> bool: return map.get_cell_source_id(0, center) >= 0, 10.0):
		done(false)
		return
	var rows: Array = []
	for turns in 4:
		for kind_index in KINDS.size():
			var cell := center + Vector2i(-8 + turns * 5, -4 + kind_index * 6)
			rows.append([KINDS[kind_index], 1, cell, turns])
	if map.replace_structures(rows) != 8:
		done(false)
		return
	var wall: Array[Vector2i] = [
		center + Vector2i(-9, -3),
		center + Vector2i(-9, -2),
		center + Vector2i(-9, -1),
	]
	map.replace_wall_cells_from_host(wall)
	var mine := map.find_child("MineCart_*", false, false) as AnimatedSprite2D
	var mill := map.find_child("SawmillAnim_*", false, false) as AnimatedSprite2D
	if mine == null or mill == null:
		done(false)
		return
	step("capture all plot orientations")
	await snapshot("production-rotations")
	var mine_frame := mine.frame
	var mill_frame := mill.frame
	if not await wait_until(
		func() -> bool: return mine.frame != mine_frame and mill.frame != mill_frame, 4.0
	):
		done(false)
		return
	await snapshot("production-cycling")
	if OS.has_environment("FLAGORIA_PRODUCTION_CAST_PROFILE"):
		done(await _profile(map))
		return
	done(await _reload_and_demolish(center))


func _reload_and_demolish(center: Vector2i) -> bool:
	if not await _reload():
		return false
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	if not await wait_until(func() -> bool: return map.get_cell_source_id(0, center) >= 0, 10.0):
		return false
	await snapshot("production-reloaded")
	for id: int in map.placed_structures().keys():
		var kind: String = map.placed_structures()[id]["name"]
		if kind in KINDS and not map.remove_structure(id):
			return false
	await snapshot("production-demolished")
	return true


func _reload() -> bool:
	step("save and reload the production plots")
	var map_gen := root.get_node("MapGen")
	var saved: Array[String] = []
	var receive := func(path: String) -> void: saved.append(path)
	map_gen.map_saved.connect(receive)
	var wrote := (
		await menu_save() and await wait_until(func() -> bool: return not saved.is_empty(), 5.0)
	)
	map_gen.map_saved.disconnect(receive)
	if not wrote:
		return false
	await click(MAIN_MENU_BUTTON)
	if not await wait_until(menu_root_visible, 10.0):
		return false
	if map_gen.load_map_inputs(saved[0]) != "":
		return false
	if not await start_game():
		return false
	var reloaded_map: TileMap = current_scene.get_node(WORLD_MAP)
	var count := 0
	for placement: Dictionary in reloaded_map.placed_structures().values():
		if placement["name"] in KINDS:
			count += 1
	return count == 8


func _profile(map: TileMap) -> bool:
	step("profile 30 seconds per variant at a fixed camera")
	root.size = Vector2i(960, 540)
	var cast := map.get_node("ProductionGroundCasts") as Node2D
	if cast == null:
		return false
	var samples := [[], []]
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
			last = now
		steady_redraws += redraws[0] - redraws_before
	print("PROFILE samples before=%d after=%d" % [samples[0].size(), samples[1].size()])
	var p95: Array[float] = []
	for sample: Array in samples:
		sample.sort()
		p95.append(sample[ceili(sample.size() * 0.95) - 1])
	var delta := p95[1] - p95[0]
	print(
		(
			"PROFILE frame p95 before=%.3f ms after=%.3f ms delta=%.3f ms steady redraws=%d"
			% [p95[0], p95[1], delta, steady_redraws]
		)
	)
	return delta <= 0.5 and steady_redraws == 0
