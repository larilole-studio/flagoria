extends "res://tests/helpers/probe_base.gd"
## One peer of a castle sync session (#278).
## Host: --host --save --port --out. Client: --port --out --mode [--shot].
## Modes: play (the first joiner), watch (a late joiner), drive (screenshot).

var _shot := false


func _run() -> void:
	var save := option("--save")
	var host := has_option("--host")
	var mode := option("--mode", "watch")
	var shot := option("--shot")
	if host and save == "":
		printerr("castle_sync_probe: needs --port, --out, --save with --host, and the main scene")
		quit(1)
		return
	var main = await open_game(host)
	if main == null:
		printerr("castle_sync_probe: needs --port, --out, --save with --host, and the main scene")
		quit(1)
		return
	main.get_node("CanvasLayer2/MainMenu").hide()
	if host:
		var error := host_saved_game(main, save)
		if error != "":
			printerr("castle_sync_probe: could not host %s: %s" % [save, error])
			quit(1)
			return
		main.get_node("World/TowerCapture").set_physics_process(false)
		for node in main.get_node("World/Mobs").get_children():
			if node is Mob:
				node.global_position = Vector2(100000, 100000)
		host_listening()
	else:
		await join_game(main)
	var world = main.get_node("World/worldMap")
	var framed := false
	var budget := WaitBudget.new(90000)
	while game_active(main, budget):
		if main.multiplayer == null:
			break
		var me: Node2D = main.get_node_or_null("World/" + str(main.multiplayer.get_unique_id()))
		var ready := main.world_params != null and me != null
		if not host and mode == "drive" and ready and not framed and _castle_count(world) >= 2:
			framed = true
			me.global_position = _viewpoint(world)
			## The host drive shows an 854×480 phone window. A second process
			## started with --script keeps a smaller stretch rect unless the
			## window is resized twice after the scale mode is set.
			var win := main.get_window()
			win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
			win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
			win.content_scale_size = Vector2i(480, 270)
			win.size = Vector2i(480, 270)
			await _frames(2)
			win.size = Vector2i(854, 480)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_position(Vector2i(0, 0))
			DisplayServer.window_set_size(Vector2i(854, 480))
			await _frames(15)
			if shot != "" and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				var image := _without_clear_margin(win.get_texture().get_image())
				_shot = image.save_png(shot) == OK
			else:
				_shot = true
		if snapshot_due(main):
			_write(main, world, me)
		await process_frame
	finish(main, func() -> void: _write(main, world, local_player(main)))


func _peer_id(main) -> String:
	if main == null or main.multiplayer == null:
		return ""
	return str(main.multiplayer.get_unique_id())


func _castle_count(world) -> int:
	var n := 0
	for entry in world.placed_structures().values():
		if str(entry["name"]) == "castle":
			n += 1
	return n


func _viewpoint(world) -> Vector2:
	## South of the castles, so both castles sit in the phone view.
	var sum := Vector2.ZERO
	var n := 0
	for entry in world.placed_structures().values():
		if str(entry["name"]) != "castle":
			continue
		var anchor: Vector2i = entry["anchor"]
		sum += Vector2(anchor)
		n += 1
	if n == 0:
		return Vector2.ZERO
	var mid := Vector2i(roundi(sum.x / n), roundi(sum.y / n))
	var view := mid + Vector2i(0, 2)
	if not world.predicted_clear(view):
		view = world.resolve_player_spawn()
	return world.to_global(world.map_to_local(view))


func _without_clear_margin(image: Image) -> Image:
	## A second window can leave the default clear color beside the stretch rect.
	var w := image.get_width()
	var h := image.get_height()
	if w < 2 or h < 2:
		return image
	var corner := image.get_pixel(0, 0)
	if corner.r > 0.35 or absf(corner.r - corner.g) > 0.02 or absf(corner.g - corner.b) > 0.02:
		return image
	var min_x := 0
	var max_x := w - 1
	var min_y := 0
	var max_y := h - 1
	while min_x < max_x and _column_is(image, min_x, corner):
		min_x += 1
	while max_x > min_x and _column_is(image, max_x, corner):
		max_x -= 1
	while min_y < max_y and _row_is(image, min_y, min_x, max_x, corner):
		min_y += 1
	while max_y > min_y and _row_is(image, max_y, min_x, max_x, corner):
		max_y -= 1
	if min_x == 0 and min_y == 0 and max_x == w - 1 and max_y == h - 1:
		return image
	return image.get_region(Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1))


func _column_is(image: Image, x: int, color: Color) -> bool:
	for y in image.get_height():
		if image.get_pixel(x, y).is_equal_approx(color) == false:
			return false
	return true


func _row_is(image: Image, y: int, min_x: int, max_x: int, color: Color) -> bool:
	for x in range(min_x, max_x + 1):
		if image.get_pixel(x, y).is_equal_approx(color) == false:
			return false
	return true


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _write(main, world, me: Node2D) -> void:
	if probe_out == "":
		return
	var castles := []
	if main != null and main.world_params != null:
		var placed: Dictionary = world.placed_structures()
		var ids := placed.keys()
		ids.sort()
		var towers: Dictionary = world._structures.towers()
		var castle := StartCastle.structure()
		for id in ids:
			if str(placed[id]["name"]) != "castle":
				continue
			var anchor: Vector2i = placed[id]["anchor"]
			var flag := Vector2i.ZERO
			if towers.has(id) and not towers[id].is_empty():
				flag = towers[id][0]
			var blocks := 0
			var cells: PackedStringArray = []
			for cell: Vector2i in StructurePlacer.footprint(castle, anchor):
				var clear: bool = world.is_clear_ground(cell)
				if not clear:
					blocks += 1
				var drawn: Vector2i = world.get_cell_atlas_coords(1, cell)
				var predicted: Array = world.predict_cell(cell)
				cells.append(
					(
						"%d,%d,%d,%d,%d,%d,%d"
						% [
							cell.x,
							cell.y,
							drawn.x,
							drawn.y,
							predicted[1].x,
							predicted[1].y,
							0 if clear else 1
						]
					)
				)
			cells.sort()
			if flag != Vector2i.ZERO:
				world.is_clear_ground(flag)
			var gate: Vector2i = world.predict_cell(flag)[1]
			(
				castles
				. append(
					{
						"owner": int(placed[id]["owner"]),
						"x": anchor.x,
						"y": anchor.y,
						"gate": [gate.x, gate.y],
						"flag_at_gate": flag == anchor,
						"blocks": blocks,
						"cells": "|".join(cells),
					}
				)
			)
	write_result(
		{
			"id": _peer_id(main),
			"ready": main != null and main.world_params != null and me != null,
			"castles": castles,
			"shot": _shot,
			"errors": _errors.snapshot(),
		}
	)
