extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --display
## Worlds list inset and touch scroll at desktop and wide landscape sizes.

const WORLDS := "CanvasLayer2/MainMenu/MarginContainer/VBoxContainer/WorldsButton"
const SCROLL := "CanvasLayer2/WorldsPanel/Margin/VBox/Body/ListInset/Scroll"
const LIST := SCROLL + "/List"
const SAVE_COUNT := 16
const WORLDS_BACK := "CanvasLayer2/WorldsPanel/Margin/VBox/Body/Actions/Back"


func run() -> void:
	if not await _seed_saves():
		done(false)
		return
	if change_scene_to_file(MAIN) != OK:
		done(false)
		return
	if not await wait_until(
		func() -> bool: return current_scene != null and current_scene.has_node(WORLDS),
		START_TIMEOUT_S
	):
		done(false)
		return
	for spec in [
		{"name": "desktop", "size": Vector2i(1920, 1080)},
		{"name": "landscape", "size": Vector2i(2400, 1080)},
	]:
		step("scroll-%s" % spec["name"])
		if not await _capture_scroll(spec["name"], spec["size"]):
			done(false)
			return
	done(true)


func _seed_saves() -> bool:
	DirAccess.make_dir_recursive_absolute(MapSave.SAVE_DIR)
	for i in SAVE_COUNT:
		var params := MapGenParams.make_defaults()
		params.altitude_seed = 5000 + i
		params.moisture_seed = 5001 + i
		params.temperature_seed = 5002 + i
		params.items_seed = 5003 + i
		params.biome_seed = 5004 + i
		var saved := MapSave.save_world(WorldSave.new(params), "drive-scroll-%02d" % i)
		if saved["error"] != "":
			printerr("worlds_list_scroll drive: save %s" % saved["error"])
			return false
	await process_frame
	return true


func _capture_scroll(label: String, size: Vector2i) -> bool:
	if current_scene.has_node(SCROLL) and current_scene.get_node(SCROLL).is_visible_in_tree():
		await click(WORLDS_BACK)
		await process_frame
	root.size = size
	var vp: Viewport = current_scene.get_viewport()
	vp.size = size
	await process_frame
	await process_frame
	await click(WORLDS)
	var scroll: ScrollContainer = current_scene.get_node(SCROLL)
	if not await wait_until(func() -> bool: return scroll.is_visible_in_tree(), 5.0):
		printerr("worlds_list_scroll drive: scroll box not visible")
		return false
	var list: ItemList = current_scene.get_node(LIST)
	if list.item_count < SAVE_COUNT:
		printerr("worlds_list_scroll drive: %d rows" % list.item_count)
		return false
	var clip_top := to_window(scroll, Vector2.ZERO).y
	var clip_bottom := to_window(scroll, scroll.size).y
	var bottom_gap := root.size.y - clip_bottom
	print(
		"worlds list %s (%s): top %.0f, bottom %.0f px" % [label, root.size, clip_top, bottom_gap]
	)
	if root.size != size or bottom_gap < 180.0 or absf(clip_top - bottom_gap) > 32.0:
		printerr("worlds_list_scroll drive: the list does not have a matching bottom inset")
		return false
	await snapshot("%s-top" % label)
	var selected := await _select_last_save(label, scroll, list, clip_top, clip_bottom)
	await click(WORLDS_BACK)
	return selected


func _select_last_save(
	label: String, scroll: ScrollContainer, list: ItemList, clip_top: float, clip_bottom: float
) -> bool:
	var scrollbar := scroll.get_v_scroll_bar()
	var end := int(scrollbar.max_value - scrollbar.page)
	for _drag in 12:
		if scroll.scroll_vertical >= end - 1 or not await _drag_scroll(scroll):
			break
	if end <= 0 or scroll.scroll_vertical < end - 1:
		printerr("worlds_list_scroll drive: drag did not reach the end at %s" % label)
		return false
	var pick := list.item_count - 1
	var rect := list.get_item_rect(pick)
	if to_window(list, rect.position).y < clip_top or to_window(list, rect.end).y > clip_bottom:
		printerr("worlds_list_scroll drive: the last save is clipped at %s" % label)
		return false
	var at := to_window(list, rect.position + rect.size * 0.5)
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	await process_frame
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await process_frame
	if not list.get_selected_items().has(pick):
		printerr("worlds_list_scroll drive: tap did not select row %d at %s" % [pick, label])
		return false
	await snapshot("%s-last-save" % label)
	return true


func _drag_scroll(scroll: ScrollContainer) -> bool:
	var before := scroll.scroll_vertical
	var start := to_window(scroll, Vector2(scroll.size.x * 0.5, scroll.size.y * 0.8))
	var end := to_window(scroll, Vector2(scroll.size.x * 0.5, scroll.size.y * 0.2))
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = start
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	var prev := start
	for i in range(1, 12):
		var pos := start.lerp(end, float(i) / 11.0)
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = pos
		drag.relative = pos - prev
		prev = pos
		Input.parse_input_event(drag)
		await process_frame
	touch.pressed = false
	touch.position = end
	Input.parse_input_event(touch)
	await process_frame
	return scroll.scroll_vertical > before
