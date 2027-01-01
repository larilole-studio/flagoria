extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49
## Walk, then latch the Run button and walk the same way again. The second
## stretch is farther. Snapshots: before-run (button up), after-run (latched).
## Start with bin/launch.sh drives/run_control.gd --seed 49.

const RUN_BUTTON := "CanvasLayer1/RunButton"
const CASTLE_POPUP := "CanvasLayer1/ProductionLevel"
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
## Short enough to stay on the open ground next to the spawn, long enough
## that twice the walk acceleration is a longer stretch.
const MEASURE_FRAMES := 12
const TRY_ORDER := ["ui_left", "ui_right", "ui_up", "ui_down"]

var _peer_port := OS.get_environment("FLAGORIA_RUN_PORT").to_int()
var _peer_file := OS.get_environment("FLAGORIA_RUN_POSITION_FILE")


func run() -> void:
	if _peer_port > 0 and _peer_file.is_empty():
		_fail("set FLAGORIA_RUN_POSITION_FILE to a fresh shared file path")
		return
	if OS.get_environment("FLAGORIA_RUN_ROLE") == "observer":
		if await _join_from_menu(_peer_port):
			done(await _observe_stop())
		return
	if not await start_game(_peer_port if _peer_port > 0 else -1):
		return
	if _peer_port > 0:
		if not await wait_until(
			func() -> bool: return get_multiplayer().get_peers().size() == 1, 35.0
		):
			_fail("the observing peer did not join")
			return
		done(await _stop_at_castle())
		return
	await _show_run_speed()


func _show_run_speed() -> void:
	_phone_portrait()
	await snapshot("before-run")
	await _snapshot_run_zoom("run-off")
	var button: RunControl = current_scene.get_node(RUN_BUTTON) as RunControl
	for action in TRY_ORDER:
		step("walk")
		var walked := await _burst(action, MEASURE_FRAMES)
		step("run")
		await click(RUN_BUTTON)
		if not button.running():
			printerr("run control: tap did not latch")
			done(false)
			return
		var ran := await _burst(action, MEASURE_FRAMES)
		print("run control: %s walked %.1f px, ran %.1f px" % [action, walked, ran])
		if walked > 1.5 and ran > walked * 1.4:
			await snapshot("after-run")
			await _snapshot_run_zoom("run-on")
			await click(RUN_BUTTON)
			done(not button.running() and await _stop_at_castle())
			return
		await click(RUN_BUTTON)
		if button.running():
			printerr("run control: tap did not turn run off")
			done(false)
			return
	printerr("run control: no direction was faster while running")
	done(false)


func _snapshot_run_zoom(label: String) -> void:
	var dir := OS.get_environment("VERIFY_EVIDENCE_DIR")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var pad := 6
	var vp := current_scene.get_viewport()
	var img_size := root.get_texture().get_size()
	var vis := vp.get_visible_rect().size
	var scale := Vector2(img_size.x / vis.x, img_size.y / vis.y)
	var run := current_scene.get_node(RUN_BUTTON) as Control
	var region := _scaled_pixels(run.get_global_rect(), scale, pad)
	var attack := current_scene.get_node("CanvasLayer1/TouchScreenButton") as TouchScreenButton
	if attack != null and attack.texture_normal != null:
		var atk_rect := Rect2(
			attack.global_position, attack.texture_normal.get_size() * attack.scale
		)
		region = region.merge(_scaled_pixels(atk_rect, scale, pad))
	region = region.intersection(Rect2i(Vector2i.ZERO, img_size))
	if region.size.x < 1 or region.size.y < 1:
		printerr(
			(
				"drive: run zoom skipped empty %s (run %s img %s)"
				% [region, run.get_global_rect(), img_size]
			)
		)
		return
	var img := root.get_texture().get_image()
	var crop := img.get_region(region)
	var zoom := crop.duplicate()
	zoom.resize(region.size.x * 8, region.size.y * 8, Image.INTERPOLATE_NEAREST)
	var path := dir.path_join("%s.png" % label.validate_filename())
	if zoom.save_png(path) == OK:
		print("drive: run zoom %s (%s)" % [path.get_file(), region])


func _scaled_pixels(rect: Rect2, scale: Vector2, pad: int) -> Rect2i:
	var grown := rect.grow(pad)
	var pos := grown.position * scale
	var end := grown.end * scale
	return Rect2i(int(pos.x), int(pos.y), int(end.x - pos.x), int(end.y - pos.y))


func _phone_portrait() -> void:
	var win := current_scene.get_window()
	win.size = Vector2i(360, 640)
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	await process_frame
	await process_frame


func _burst(action: String, frames: int) -> float:
	var start := hero().position
	await hold(action, frames)
	return hero().position.distance_to(start)


func _stop_at_castle() -> bool:
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var actor := hero() as CharacterBody2D
	var feet := actor.get_node("CollisionShape2D") as CollisionShape2D
	var anchor := StartCastle.home_anchor(map, get_multiplayer().get_unique_id())
	var front := anchor + StartCastle.GATE_FRONT
	step("walk south of the castle gate and latch Run")
	if not await Walk.follow(self, map, actor, front + Vector2i.DOWN * 2):
		return _fail("could not reach the approach lane")
	await tap_key(KEY_3)
	var edge := map.to_global(map.map_to_local(front)).y - map.tile_set.tile_size.y / 2.0
	if not await _run_to_release(actor, feet, edge + 13.0):
		return false
	if not await wait_until(func() -> bool: return actor.velocity == Vector2.ZERO, 1.0):
		return _fail("the hero did not come to rest")
	var bounds := feet.global_transform * feet.shape.get_rect()
	if bounds.position.y < edge:
		return _fail("the hero's feet crossed the castle footprint")
	var stopped := actor.global_position
	print("run control: stopped at %s with %.2f px clearance" % [stopped, bounds.position.y - edge])
	step("tap the castle after releasing movement")
	await tap_cell(anchor)
	var popup := current_scene.get_node(CASTLE_POPUP) as Control
	if not popup.visible or actor.global_position != stopped:
		return _fail("castle interaction did not open with the hero at rest")
	await snapshot("stopped-at-castle")
	return _peer_port == 0 or await _publish_stop(stopped)


func _run_to_release(actor: CharacterBody2D, feet: Node2D, release_y: float) -> bool:
	await click(RUN_BUTTON)
	var button := current_scene.get_node(RUN_BUTTON) as RunControl
	if not button.running():
		return _fail("Run did not latch for the castle approach")
	step("run toward the castle and release outside the gate")
	Input.action_press("ui_up")
	for _tick in 90:
		await physics_frame
		if feet.global_position.y <= release_y:
			break
	Input.action_release("ui_up")
	if feet.global_position.y > release_y or actor.velocity.y >= 0.0:
		return _fail("the hero did not reach the release point while running")
	return true


func _publish_stop(stopped: Vector2) -> bool:
	var position_file := FileAccess.open(_peer_file + ".tmp", FileAccess.WRITE)
	if position_file == null:
		return _fail("could not record the owner's resting position")
	position_file.store_var(stopped)
	position_file.close()
	if DirAccess.rename_absolute(_peer_file + ".tmp", _peer_file) != OK:
		return _fail("could not publish the owner's resting position")
	return await wait_until(func() -> bool: return get_multiplayer().get_peers().is_empty(), 12.0)


func _observe_stop() -> bool:
	step("wait for the owner to stop and compare its replicated position")
	if not await wait_until(func() -> bool: return FileAccess.file_exists(_peer_file), 25.0):
		return _fail("the owner did not publish a resting position")
	var stopped: Vector2 = FileAccess.open(_peer_file, FileAccess.READ).get_var()
	var replica := current_scene.get_node("World/1") as Node2D
	if not await wait_until(
		func() -> bool: return replica.global_position.distance_to(stopped) <= 1.0, 5.0
	):
		return _fail("the replica did not settle within 1 world px of the owner")
	print(
		(
			"run control: replica settled %.3f world px from the owner"
			% replica.global_position.distance_to(stopped)
		)
	)
	return true
